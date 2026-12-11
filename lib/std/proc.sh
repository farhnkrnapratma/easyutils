# SPDX-FileCopyrightText: 2026 Farhan Kurnia Pratama
#
# SPDX-License-Identifier: MIT OR Apache-2.0

# shellcheck shell=bash
# shellcheck disable=SC2034
[[ ${_STD_PROC_LOADED-} == 1 ]] && return 0
_STD_PROC_LOADED=1
std::core::import fs lock log

std::proc::cleanup()
{
  local p
  for p in "${_STD_TMP[@]}"; do
    rm -rf -- "$p" 2> /dev/null || true
  done
  std::lock::release || true
}

_std_proc_on_signal()
{
  local sig=$1 status
  case $sig in
    INT) status=130 ;;
    TERM) status=143 ;;
    HUP) status=129 ;;
    *) status=1 ;;
  esac
  trap - "$sig"
  std::proc::cleanup
  kill -s "$sig" "$$"
  exit "$status"
}

std::proc::install_traps()
{
  trap std::proc::cleanup EXIT
  trap '_std_proc_on_signal INT' INT
  trap '_std_proc_on_signal TERM' TERM
  trap '_std_proc_on_signal HUP' HUP
}

std::proc::act()
{
  if ((STD_DRY_RUN)); then
    std::log::dry "$*"
    return 0
  fi
  "$@"
}
