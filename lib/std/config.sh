# SPDX-FileCopyrightText: 2026 Farhan Kurnia Pratama
#
# SPDX-License-Identifier: MIT OR Apache-2.0

# shellcheck shell=bash
# shellcheck disable=SC2034
[[ ${_STD_CONFIG_LOADED-} == 1 ]] && return 0
_STD_CONFIG_LOADED=1
std::core::import toml cli fs log version

declare -gA CFG_TYPE=()
declare -gA CFG_DEFAULT=()
declare -gA CFG_ENUM=()
declare -gA CFG_VAL=()
declare -gA CFG_LIST=()
declare -gA CFG_LISTLEN=()
declare -gA CFG_ALIAS=()
declare -gA CFG_ALIAS_INVERT=()
declare -ga CFG_KEYS=()
CFG_ENV_PREFIX=
CFG_ERROR=
CFG_WARNINGS=()

_CFG_SNAKE='^[a-z][a-z0-9_]*$'
_CFG_NAME='^[a-z0-9][a-z0-9_-]*$'

std::config::define()
{
  local key=$1 type=$2 default=$3
  shift 3
  CFG_TYPE[$key]=$type
  CFG_DEFAULT[$key]=$default
  CFG_ENUM[$key]="$*"
  CFG_KEYS+=("$key")
}

std::config::alias()
{
  local old=$1 new=$2 invert=${3-0}
  CFG_ALIAS[$old]=$new
  CFG_ALIAS_INVERT[$old]=$invert
}

_cfg_fail()
{
  CFG_ERROR=$1
  return 1
}

_cfg_match()
{
  local re=${1//./\\.}
  re=^${re//\*/[^.]+}\$
  [[ $2 =~ $re ]]
}

_cfg_schema_for()
{
  local path=$1 key
  _CFG_SCHEMA_KEY=
  if [[ -n ${CFG_TYPE[$path]+x} ]]; then
    _CFG_SCHEMA_KEY=$path
    return 0
  fi
  for key in "${CFG_KEYS[@]}"; do
    if [[ $key == *'*'* ]] && _cfg_match "$key" "$path"; then
      _CFG_SCHEMA_KEY=$key
      return 0
    fi
  done
  return 1
}

_cfg_check_value()
{
  local key=$1 type=$2 value=$3 e
  case $type in
    bool)
      [[ $value == true || $value == false ]] || _cfg_fail "$key: expected true or false"
      ;;
    int)
      [[ $value =~ ^-?[0-9]+$ ]] || _cfg_fail "$key: expected an integer"
      ;;
    string)
      return 0
      ;;
    enum)
      for e in ${CFG_ENUM[$key]}; do
        [[ $value == "$e" ]] && return 0
      done
      _cfg_fail "$key: must be one of: ${CFG_ENUM[$key]}"
      ;;
    duration)
      [[ $value =~ ^[0-9]+(s|min|h|d)?$ ]] || _cfg_fail "$key: expected seconds or a duration such as 10min, 6h or 1d"
      ;;
    strarray)
      return 0
      ;;
    *)
      _cfg_fail "$key: unknown schema type $type"
      ;;
  esac
}

_cfg_type_matches()
{
  local have=$1 want=$2
  case $want in
    bool) [[ $have == boolean ]] ;;
    int) [[ $have == integer ]] ;;
    string | enum | duration) [[ $have == string || ($want == duration && $have == integer) ]] ;;
    strarray) [[ $have == array ]] ;;
    *) return 1 ;;
  esac
}

_cfg_split()
{
  local s=${1#"$TOML_SEP"}
  _CFG_SEGS=()
  while [[ $s == *"$TOML_SEP"* ]]; do
    _CFG_SEGS+=("${s%%"$TOML_SEP"*}")
    s=${s#*"$TOML_SEP"}
  done
  _CFG_SEGS+=("$s")
}

std::config::load()
{
  local file=$1 path type value dotted key parent i elem n inverted
  CFG_ERROR=
  CFG_VAL=()
  CFG_LIST=()
  CFG_LISTLEN=()
  CFG_WARNINGS=()
  if [[ ! -e $file ]]; then
    return 0
  fi
  if ! std::toml::load "$file"; then
    CFG_ERROR=$TOML_ERROR
    return 1
  fi
  for path in "${!TOML_TYPE[@]}"; do
    type=${TOML_TYPE[$path]}
    case $type in
      table | implicit | dotted | inline | aot | aot-item) continue ;;
    esac
    parent=${path%"$TOML_SEP"*}
    if [[ -n $parent && $parent != "$path" && ${TOML_TYPE[$parent]-} == array ]]; then
      continue
    fi
    _cfg_split "$path"
    printf -v dotted '%s.' "${_CFG_SEGS[@]}"
    dotted=${dotted%.}
    inverted=0
    if [[ -n ${CFG_ALIAS[$dotted]+x} ]]; then
      CFG_WARNINGS+=("$file: '$dotted' is deprecated, use '${CFG_ALIAS[$dotted]}'")
      inverted=${CFG_ALIAS_INVERT[$dotted]}
      dotted=${CFG_ALIAS[$dotted]}
    fi
    if ! _cfg_schema_for "$dotted"; then
      _cfg_fail "$file: unknown setting '$dotted'" || {
        return 1
      }
    fi
    key=$_CFG_SCHEMA_KEY
    if [[ $type == array ]]; then
      if [[ ${CFG_TYPE[$key]} != strarray ]]; then
        _cfg_fail "$file: $dotted: wrong type (array), expected ${CFG_TYPE[$key]}"
        return 1
      fi
      n=${TOML_LEN[$path]}
      for ((i = 0; i < n; i++)); do
        elem=$path$TOML_SEP$i
        if [[ ${TOML_TYPE[$elem]-} != string ]]; then
          _cfg_fail "$file: $dotted: array elements must be strings"
          return 1
        fi
        CFG_LIST["$dotted.$i"]=${TOML_VAL[$elem]}
      done
      CFG_LISTLEN[$dotted]=$n
      continue
    fi
    value=${TOML_VAL[$path]}
    if ((inverted)) && [[ $type == boolean ]]; then
      if [[ $value == true ]]; then value=false; else value=true; fi
    fi
    if ! _cfg_type_matches "$type" "${CFG_TYPE[$key]}"; then
      _cfg_fail "$file: $dotted: wrong type ($type), expected ${CFG_TYPE[$key]}"
      return 1
    fi
    if ! _cfg_check_value "$key" "${CFG_TYPE[$key]}" "$value"; then
      _cfg_fail "$file: $dotted: $CFG_ERROR"
      return 1
    fi
    CFG_VAL[$dotted]=$value
  done
  return 0
}

std::config::get()
{
  local -n _cgo=$1
  local path=$2 env_name key _cg_val
  if [[ -n $CFG_ENV_PREFIX ]]; then
    env_name=${CFG_ENV_PREFIX}_${path//./_}
    env_name=${env_name^^}
    if [[ -n ${!env_name+x} ]]; then
      _cgo=${!env_name}
      return 0
    fi
  fi
  if [[ -n ${CFG_VAL[$path]+x} ]]; then
    _cgo=${CFG_VAL[$path]}
    return 0
  fi
  if _cfg_schema_for "$path"; then
    key=$_CFG_SCHEMA_KEY
    _cg_val=${CFG_DEFAULT[$key]}
    _cgo=$_cg_val
    return 0
  fi
  return 1
}

std::config::list_get()
{
  local -n _clo=$1
  local path=$2 i n
  _clo=()
  if [[ -n ${CFG_LISTLEN[$path]+x} ]]; then
    n=${CFG_LISTLEN[$path]}
    for ((i = 0; i < n; i++)); do
      _clo+=("${CFG_LIST["$path.$i"]}")
    done
    return 0
  fi
  if _cfg_schema_for "$path"; then
    local -a words=()
    read -r -a words <<< "${CFG_DEFAULT[$_CFG_SCHEMA_KEY]}"
    _clo=("${words[@]}")
    return 0
  fi
  return 1
}

std::config::has_file_value()
{
  [[ -n ${CFG_VAL[$1]+x} ]]
}

std::config::has_value()
{
  local env_name
  if [[ -n $CFG_ENV_PREFIX ]]; then
    env_name=${CFG_ENV_PREFIX}_${1//./_}
    env_name=${env_name^^}
    [[ -n ${!env_name+x} ]] && return 0
  fi
  [[ -n ${CFG_VAL[$1]+x} ]]
}

std::config::duration_seconds()
{
  local v=$1 n
  if [[ $v =~ ^([0-9]+)(s|min|h|d)?$ ]]; then
    n=${BASH_REMATCH[1]}
    case ${BASH_REMATCH[2]-s} in
      s | '') _CFG_SECONDS=$n ;;
      min) _CFG_SECONDS=$((n * 60)) ;;
      h) _CFG_SECONDS=$((n * 3600)) ;;
      d) _CFG_SECONDS=$((n * 86400)) ;;
    esac
    return 0
  fi
  return 1
}

# The cache key: the file's text, the schema and the version, so an edit, a
# new setting or an upgrade each parse the file again.
_cfg_cache_key()
{
  local -n _cck_out=$1
  local k
  _cck_out="$EASYUTILS_VERSION"$'\n'"$2"$'\n'
  for k in "${CFG_KEYS[@]}"; do
    _cck_out+="$k ${CFG_TYPE[$k]} ${CFG_ENUM[$k]};"
  done
  for k in "${!CFG_ALIAS[@]}"; do
    _cck_out+="$k>${CFG_ALIAS[$k]} ${CFG_ALIAS_INVERT[$k]};"
  done
  _cck_out+=$'\n'"$3"
}

_CFG_CACHE_MAGIC='easyutils-config-cache 1'
# Tools also read tables such as [[job]] straight from the TOML store.
_CFG_CACHE_VARS=(CFG_VAL CFG_LIST CFG_LISTLEN CFG_WARNINGS TOML_TYPE TOML_VAL TOML_LEN TOML_ORDER)
_CFG_CACHE_INDEXED=' CFG_WARNINGS TOML_ORDER '

# The cache is NUL-separated data, never sourced: magic, key, then per array
# its name, its entry count and each index and value. A cache that is missing,
# unsafe, corrupt or stale is ignored, never an error.
_cfg_cache_restore()
{
  local cache=$1 key=$2 reason i n v j end
  local -a rec=()
  std::fs::unsafe_reason reason "$cache"
  [[ -z $reason ]] || return 1
  mapfile -d '' -t rec < "$cache" 2> /dev/null || return 1
  [[ ${rec[0]-} == "$_CFG_CACHE_MAGIC" && ${rec[1]-} == "$key" ]] || return 1
  i=2
  for v in "${_CFG_CACHE_VARS[@]}"; do
    [[ ${rec[i]-} == "$v" && ${rec[i + 1]-} =~ ^[0-9]{1,6}$ ]] || return 1
    end=$((i + 2 + 2 * 10#${rec[i + 1]}))
    ((end <= ${#rec[@]})) || return 1
    # An indexed array's subscript is arithmetic, which would run $(...) in it.
    if [[ $_CFG_CACHE_INDEXED == *" $v "* ]]; then
      for ((j = i + 2; j < end; j += 2)); do
        [[ ${rec[j]} =~ ^(0|[1-9][0-9]{0,8})$ ]] || return 1
      done
    else
      for ((j = i + 2; j < end; j += 2)); do
        [[ -n ${rec[j]} ]] || return 1
      done
    fi
    i=$end
  done
  ((i == ${#rec[@]})) || return 1
  i=2
  for v in "${_CFG_CACHE_VARS[@]}"; do
    local -n _ccr_arr=$v
    _ccr_arr=()
    n=$((10#${rec[i + 1]}))
    end=$((i + 2 + 2 * n))
    for ((j = i + 2; j < end; j += 2)); do
      _ccr_arr["${rec[j]}"]=${rec[j + 1]}
    done
    unset -n _ccr_arr
    i=$end
  done
}

_cfg_cache_save()
{
  local cache=$1 key=$2 dir=${1%/*} tmp v k
  ((STD_DRY_RUN)) && return 0
  [[ -d $dir ]] || (umask 077 && mkdir -p -- "$dir") 2> /dev/null || return 0
  [[ ! -L $dir && -O $dir ]] || return 0
  std::fs::mktemp "$dir" 2> /dev/null || return 0
  tmp=$_STD_TMP_OUT
  {
    printf '%s\0%s\0' "$_CFG_CACHE_MAGIC" "$key"
    for v in "${_CFG_CACHE_VARS[@]}"; do
      local -n _ccs_arr=$v
      printf '%s\0%s\0' "$v" "${#_ccs_arr[@]}"
      for k in "${!_ccs_arr[@]}"; do
        printf '%s\0%s\0' "$k" "${_ccs_arr[$k]}"
      done
      unset -n _ccs_arr
    done
  } > "$tmp" 2> /dev/null || return 0
  mv -f -- "$tmp" "$cache" 2> /dev/null || rm -f -- "$tmp"
}

# std::config::load_file PATH: load PATH, or return 1 when it does not exist.
# The validated result is cached in the tool's state directory as config.cache.
std::config::load_file()
{
  local path=$1 w reason text='' key cache='' state=${XDG_STATE_HOME:-${HOME-}/.local/state}
  std::fs::exists "$path" || return 1
  std::fs::unsafe_reason reason "$path"
  [[ -z $reason ]] || std::cli::config_die "configuration $reason: $path"
  if [[ $state == /* && $state != *..* ]]; then
    cache=$state/easyutils/$STD_TOOL/config.cache
    LC_ALL=C IFS= read -r -d '' text < "$path" || true
    _cfg_cache_key key "$path" "$text"
  fi
  if [[ -z $cache ]] || ! _cfg_cache_restore "$cache" "$key"; then
    std::config::load "$path" || std::cli::config_die "invalid $path: $CFG_ERROR"
    [[ -z $cache ]] || _cfg_cache_save "$cache" "$key"
  fi
  for w in "${CFG_WARNINGS[@]}"; do
    std::log::warn "$w"
  done
}

std::config::write_default()
{
  local path=$1
  [[ ! -L $path ]] || std::cli::die "refusing to overwrite symlink: $path"
  [[ ! -e $path ]] || std::cli::die "config already exists, not overwriting: $path"
  if ((STD_DRY_RUN)); then
    std::log::dry "write default config to $path"
    return 0
  fi
  std::fs::ensure_private_dir "${path%/*/*}"
  std::fs::ensure_private_dir "${path%/*}"
  std::fs::create_new "$path" 600 || std::cli::die "config already exists or cannot be written: $path"
  std::log::ok "wrote $path"
}
