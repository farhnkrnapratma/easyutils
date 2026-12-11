# shellcheck shell=bash
# shellcheck disable=SC2034
[[ ${_TOOL_SH_LOADED-} == 1 ]] && return 0
_TOOL_SH_LOADED=1

TOOL=${TOOL:-tool}
DRY_RUN=${DRY_RUN:-0}
COLOR_MODE=${COLOR_MODE:-auto}
C_RESET='' C_BOLD='' C_RED='' C_GREEN='' C_YELLOW='' C_BLUE='' C_DIM=''
_TOOL_TMP=()
_TOOL_LOCK_DIR=
_TOOL_LOCK_FD=
_TOOL_TMP_OUT=

tool_color_init()
{
  local on=0
  case $COLOR_MODE in
    always) on=1 ;;
    never) on=0 ;;
    *)
      if [[ -t 2 && -z ${NO_COLOR-} && ${TERM-} != dumb ]]; then
        on=1
      fi
      ;;
  esac
  if ((on)); then
    C_RESET=$'\e[0m' C_BOLD=$'\e[1m' C_DIM=$'\e[2m'
    C_RED=$'\e[31m' C_GREEN=$'\e[32m' C_YELLOW=$'\e[33m' C_BLUE=$'\e[34m'
  else
    C_RESET='' C_BOLD='' C_DIM='' C_RED='' C_GREEN='' C_YELLOW='' C_BLUE=''
  fi
}

_tool_stamp()
{
  printf -v _TOOL_TS '%(%Y-%m-%d %H:%M:%S)T' -1
}

log_msg()
{
  local level=$1 color=$2 stream=$3
  shift 3
  _tool_stamp
  if [[ -n ${TOOL_MSG_FILE-} ]]; then
    printf '%s\t%s\n' "$level" "$*" >> "$TOOL_MSG_FILE"
  elif ((${TOOL_PRETTY:-0})); then
    if ((${TOOL_SPIN_OPEN:-0})); then
      printf '\r\033[2K' >&"$stream"
    fi
    _tool_pretty_line "$level" "$color" "$*"
    printf '%s\n' "$_TOOL_PRETTY" >&"$stream"
  else
    printf '%s %s%-7s%s %s\n' "$_TOOL_TS" "$color" "$level" "$C_RESET" "$*" >&"$stream"
  fi
  if [[ -n ${TOOL_LOGFILE-} ]]; then
    printf '%s %-7s %s\n' "$_TOOL_TS" "$level" "$*" >> "$TOOL_LOGFILE"
  fi
}

_tool_pretty_line()
{
  case $1 in
    ERROR) _TOOL_PRETTY="$2${TOOL_SYM_ERR:-x}$C_RESET $3" ;;
    WARN) _TOOL_PRETTY="$2!$C_RESET $3" ;;
    *) _TOOL_PRETTY=$3 ;;
  esac
}

log_info()
{
  ((${TOOL_QUIET:-0})) || log_msg INFO "$C_BLUE" 2 "$*"
}
log_ok()
{
  ((${TOOL_QUIET:-0})) || log_msg OK "$C_GREEN" 2 "$*"
}
log_warn()
{
  log_msg WARN "$C_YELLOW" 2 "$*"
}
log_error()
{
  log_msg ERROR "$C_RED" 2 "$*"
}
log_dry()
{
  printf '[dry-run] %s\n' "$*" >&2
}

log_file()
{
  local level=$1
  shift
  if [[ -n ${TOOL_LOGFILE-} ]]; then
    printf '%s %-7s %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$level" "$*" >> "$TOOL_LOGFILE"
  fi
}

die()
{
  log_error "$*"
  exit "${DIE_STATUS:-1}"
}

usage_die()
{
  log_error "$*"
  exit 2
}

config_die()
{
  log_error "$*"
  exit 78
}

tool_mktemp()
{
  local dir=$1 tmp
  tmp=$(mktemp -- "$dir/.$TOOL.XXXXXX") || return 1
  _TOOL_TMP+=("$tmp")
  _TOOL_TMP_OUT=$tmp
}

tool_cleanup()
{
  local p
  for p in "${_TOOL_TMP[@]}"; do
    rm -rf -- "$p" 2> /dev/null || true
  done
  tool_unlock || true
}

_tool_on_signal()
{
  local sig=$1 status
  case $sig in
    INT) status=130 ;;
    TERM) status=143 ;;
    HUP) status=129 ;;
    *) status=1 ;;
  esac
  trap - "$sig"
  tool_cleanup
  kill -s "$sig" "$$"
  exit "$status"
}

tool_install_traps()
{
  trap tool_cleanup EXIT
  trap '_tool_on_signal INT' INT
  trap '_tool_on_signal TERM' TERM
  trap '_tool_on_signal HUP' HUP
}

tool_try_lock()
{
  local file=$1
  if command -v flock > /dev/null 2>&1; then
    exec 9>> "$file" || die "cannot open lock file: $file"
    if ! flock -n 9; then
      exec 9>&-
      return 1
    fi
    _TOOL_LOCK_FD=9
    return 0
  fi
  local dir=$file.d pid
  if mkdir -- "$dir" 2> /dev/null; then
    printf '%s\n' "$$" > "$dir/pid"
    _TOOL_LOCK_DIR=$dir
    return 0
  fi
  pid=$(cat -- "$dir/pid" 2> /dev/null || true)
  if [[ -n $pid ]] && ! kill -0 "$pid" 2> /dev/null; then
    rm -rf -- "$dir"
    mkdir -- "$dir" || die "cannot take lock: $dir"
    printf '%s\n' "$$" > "$dir/pid"
    _TOOL_LOCK_DIR=$dir
    return 0
  fi
  return 1
}

tool_lock()
{
  local file=$1
  tool_try_lock "$file" || die "another $TOOL process holds the lock: $file"
}

tool_unlock()
{
  local rc=0
  if [[ -n $_TOOL_LOCK_FD ]]; then
    flock -u "$_TOOL_LOCK_FD" || rc=$?
    exec 9>&-
    _TOOL_LOCK_FD=
  fi
  if [[ -n $_TOOL_LOCK_DIR ]]; then
    rm -rf -- "$_TOOL_LOCK_DIR" || rc=$?
    _TOOL_LOCK_DIR=
  fi
  return "$rc"
}

tool_require_owned_dir()
{
  local dir=$1 mode
  [[ ! -L $dir ]] || die "refusing symlinked directory: $dir"
  [[ -d $dir ]] || die "not a directory: $dir"
  [[ -O $dir ]] || die "directory is not owned by you: $dir"
  mode=$(stat -c '%a' -- "$dir" 2> /dev/null || stat -f '%Lp' -- "$dir")
  if ((8#$mode & 022)); then
    die "directory is writable by group or others: $dir ($mode)"
  fi
}

tool_ensure_private_dir()
{
  local dir=$1
  if [[ -L $dir ]]; then
    die "refusing symlinked directory: $dir"
  fi
  if [[ -e $dir ]]; then
    tool_require_owned_dir "$dir"
    return 0
  fi
  if ((DRY_RUN)); then
    log_dry "create directory $dir (mode 700)"
    return 0
  fi
  (umask 077 && mkdir -p -- "$dir") || die "cannot create directory: $dir"
}

tool_act()
{
  if ((DRY_RUN)); then
    log_dry "$*"
    return 0
  fi
  "$@"
}

tool_install_file()
{
  local src=$1 dest=$2 mode=$3 dir tmp
  dir=${dest%/*}
  if ((DRY_RUN)); then
    if [[ -f $dest ]] && cmp -s -- "$src" "$dest"; then
      return 0
    fi
    log_dry "install $src -> $dest (mode $mode)"
    return 0
  fi
  if [[ -L $dest ]]; then
    die "refusing to overwrite symlink: $dest"
  fi
  mkdir -p -- "$dir" || die "cannot create directory: $dir"
  tool_mktemp "$dir" || die "cannot create temporary file in $dir"
  tmp=$_TOOL_TMP_OUT
  install -m "$mode" -- "$src" "$tmp" || die "cannot write $tmp"
  mv -f -- "$tmp" "$dest" || die "cannot install $dest"
}

tool_parse_bundled()
{
  local -n _tpb_out=$1
  shift
  local arg i ch
  _tpb_out=()
  for arg; do
    if [[ $arg == -[!-]* && ${#arg} -gt 2 ]]; then
      for ((i = 1; i < ${#arg}; i++)); do
        ch=${arg:i:1}
        _tpb_out+=("-$ch")
      done
    else
      _tpb_out+=("$arg")
    fi
  done
}

tool_warn_legacy()
{
  local state_dir=$1 config_dir=$2 f
  for f in "$config_dir/config" "$state_dir/rnm-rollback.sh"; do
    if [[ -e $f ]]; then
      log_warn "legacy file ignored, remove it when you are done: $f"
    fi
  done
}

tool_self_install()
{
  local script=$1 bin=$2 libsrc=$3 libdst=$4 f
  shift 4
  if ((DRY_RUN)); then
    log_dry "install $script -> $bin"
    log_dry "install library from $libsrc -> $libdst"
    return 0
  fi
  tool_install_file "$script" "$bin" 755
  mkdir -p -- "$libdst" || die "cannot create $libdst"
  for f in "$@"; do
    tool_install_file "$libsrc/$f.sh" "$libdst/$f.sh" 644
  done
  log_ok "installed $bin"
}

tool_self_uninstall()
{
  local bin=$1 libdst=$2
  if ((DRY_RUN)); then
    log_dry "remove $bin and $libdst"
    return 0
  fi
  rm -f -- "$bin"
  rm -rf -- "$libdst"
  log_ok "uninstalled $bin"
}
