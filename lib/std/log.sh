# SPDX-FileCopyrightText: 2026 Farhan Kurnia Pratama
#
# SPDX-License-Identifier: MIT OR Apache-2.0

# shellcheck shell=bash
# shellcheck disable=SC2034
[[ ${_STD_LOG_LOADED-} == 1 ]] && return 0
_STD_LOG_LOADED=1
std::core::import term

_std_log_stamp()
{
  printf -v _STD_TS '%(%Y-%m-%d %H:%M:%S)T' -1
}

_std_log_clean()
{
  _STD_LOG_TEXT=${1//[$'\001'-$'\010'$'\013'-$'\037'$'\177']/?}
}

std::log::msg()
{
  local level=$1 color=$2 stream=$3
  shift 3
  _std_log_clean "$*"
  set -- "$_STD_LOG_TEXT"
  _std_log_stamp
  if [[ -n ${STD_MSG_FILE-} ]]; then
    printf '%s\t%s\n' "$level" "$*" >> "$STD_MSG_FILE"
  elif ((${STD_PRETTY:-0})); then
    if ((${STD_SPIN_OPEN:-0})); then
      printf '\r\033[2K' >&"$stream"
    fi
    _std_log_pretty_line "$level" "$color" "$*"
    printf '%s\n' "$_STD_PRETTY" >&"$stream"
  else
    printf '%s %s%-5s%s %s: %s\n' "$_STD_TS" "$color" "$level" "$STD_C_RESET" "$STD_TOOL" "$*" >&"$stream"
  fi
  if [[ -n ${STD_LOGFILE-} ]]; then
    printf '%s %-7s %s\n' "$_STD_TS" "$level" "$*" >> "$STD_LOGFILE"
  fi
}

_std_log_pretty_line()
{
  case $1 in
    ERROR) _STD_PRETTY="$2${STD_SYM_ERR:-x}$STD_C_RESET $3" ;;
    WARN) _STD_PRETTY="$2${STD_SYM_WARN:-!}$STD_C_RESET $3" ;;
    OK) _STD_PRETTY="$2${STD_SYM_OK:-+}$STD_C_RESET $3" ;;
    *) _STD_PRETTY=$3 ;;
  esac
}

std::log::info()
{
  ((${STD_QUIET:-0})) || std::log::msg INFO "$STD_C_BLUE" 2 "$*"
}

std::log::ok()
{
  ((${STD_QUIET:-0})) || std::log::msg OK "$STD_C_GREEN" 2 "$*"
}

std::log::warn()
{
  std::log::msg WARN "$STD_C_YELLOW" 2 "$*"
}

std::log::error()
{
  std::log::msg ERROR "$STD_C_RED" 2 "$*"
}

std::log::dry()
{
  _std_log_clean "$*"
  printf '[dry-run] %s\n' "$_STD_LOG_TEXT" >&2
}

std::log::file()
{
  local level=$1
  shift
  if [[ -n ${STD_LOGFILE-} ]]; then
    printf '%s %-7s %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$level" "$*" >> "$STD_LOGFILE"
  fi
}
