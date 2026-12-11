# shellcheck shell=bash
if [ -z "${BASH_VERSION:-}" ]; then
  printf 'common.sh: bash 4.4 or newer is required\n' >&2
  return 1
fi
case ":$SHELLOPTS:" in
  *:posix:*)
    printf '%s: bash 4.4 or newer is required; run it with bash, not sh (bash in POSIX mode)\n' "common.sh" >&2
    return 1
    ;;
esac
if ((BASH_VERSINFO[0] < 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] < 4))); then
  printf 'common.sh: bash 4.4 or newer is required (found %s)\n' "$BASH_VERSION" >&2
  return 1
fi

: "${LOG_TAG:=setup}"
: "${STD_DRY_RUN:=0}"
: "${BACKUP_SUFFIX:=.bak.$(date '+%Y%m%d%H%M%S')}"
INSTALL_TMP=

cleanup_install_tmp()
{
  [[ -z $INSTALL_TMP ]] || rm -f -- "$INSTALL_TMP"
}
trap cleanup_install_tmp EXIT

log()
{
  printf '%s [%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$LOG_TAG" "$*"
}

warn()
{
  log "WARNING: $*" >&2
}

fail()
{
  log "ERROR: $*" >&2
  exit 1
}

refuse_root()
{
  [[ ${EUID:-$(id -u)} -ne 0 ]] || fail "Security risk: this script must not be run as root."
}

require_home()
{
  [[ -n ${HOME-} && -d $HOME ]] || fail "HOME is not set or does not exist."
}

require_commands()
{
  local cmd
  local -a missing=()
  for cmd; do
    command -v "$cmd" > /dev/null 2>&1 || missing+=("$cmd")
  done
  ((${#missing[@]} == 0)) || fail "Required command(s) not found: ${missing[*]}"
}

prune_backups()
{
  local dest=$1 keep=${BACKUP_KEEP:-5} i
  local -a backups=()
  local old
  shopt -s nullglob
  backups=("$dest".bak.*)
  shopt -u nullglob
  local count=${#backups[@]}
  for ((i = 0; i < count - keep; i++)); do
    old=${backups[i]}
    if [[ -f $old && ! -L $old ]]; then
      rm -f -- "$old" || warn "Cannot remove old backup: $old"
    fi
  done
}

install_file()
{
  local src=$1 dest=$2 mode=$3 label=${4:-$1} dir tmp current
  dir=$(dirname -- "$dest")

  if [[ ! -f $src ]]; then
    warn "Missing source file: $label"
    return 1
  fi
  if [[ -L $dest ]]; then
    warn "Refusing to overwrite symlink: $dest"
    return 1
  fi
  if [[ -e $dest && ! -f $dest ]]; then
    warn "Target exists and is not a regular file: $dest"
    return 1
  fi

  if [[ -f $dest ]] && cmp -s -- "$src" "$dest"; then
    current=$(stat -c '%a' -- "$dest")
    if [[ $current == "${mode#0}" ]]; then
      log "Up to date: $dest"
    elif ((STD_DRY_RUN)); then
      log "[dry-run] Would change mode of $dest from $current to $mode"
    elif chmod -- "$mode" "$dest"; then
      log "Changed mode of $dest from $current to $mode"
    else
      warn "Cannot change mode of $dest"
      return 1
    fi
    return 0
  fi

  if ((STD_DRY_RUN)); then
    [[ ! -f $dest ]] || log "[dry-run] Would back up $dest -> $dest$BACKUP_SUFFIX"
    log "[dry-run] Would install $label -> $dest (mode $mode)"
    return 0
  fi

  if ! mkdir -p -- "$dir"; then
    warn "Cannot create directory: $dir"
    return 1
  fi
  if [[ -f $dest ]]; then
    if ! cp -p -- "$dest" "$dest$BACKUP_SUFFIX"; then
      warn "Cannot back up $dest, leaving it untouched"
      return 1
    fi
    log "Backed up $dest -> $dest$BACKUP_SUFFIX"
    prune_backups "$dest"
  fi
  if ! tmp=$(mktemp -- "$dir/.${dest##*/}.XXXXXX"); then
    warn "Cannot create a temporary file in $dir"
    return 1
  fi
  INSTALL_TMP=$tmp
  if install -m "$mode" -- "$src" "$tmp" && mv -f -- "$tmp" "$dest"; then
    INSTALL_TMP=
    log "Installed $label -> $dest (mode $mode)"
  else
    rm -f -- "$tmp"
    INSTALL_TMP=
    warn "Failed to install $label -> $dest"
    return 1
  fi
}
