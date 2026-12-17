# SPDX-FileCopyrightText: 2026 Farhan Kurnia Pratama
#
# SPDX-License-Identifier: MIT OR Apache-2.0

# shellcheck shell=bash
# shellcheck disable=SC2034
[[ ${_STD_CLI_LOADED-} == 1 ]] && return 0
_STD_CLI_LOADED=1
std::core::import log

std::cli::die()
{
  std::log::error "$*"
  exit "${STD_DIE_STATUS:-1}"
}

std::cli::usage_die()
{
  std::log::error "$*"
  exit 2
}

std::cli::config_die()
{
  std::log::error "$*"
  exit 78
}

std::cli::set_action()
{
  if [[ -n ${ACTION-} && $ACTION != "${STD_ACTION_DEFAULT-}" && $ACTION != "$1" ]]; then
    std::cli::usage_die "conflicting options: $ACTION and $1"
  fi
  ACTION=$1
}

std::cli::refuse_root()
{
  if [[ $(id -u) == 0 ]]; then
    printf '%s: refusing to run as root\n' "$STD_TOOL" >&2
    exit 1
  fi
}

std::cli::parse_bundled()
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
