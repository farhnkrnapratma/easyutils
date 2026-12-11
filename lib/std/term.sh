# SPDX-FileCopyrightText: 2026 Farhan Kurnia Pratama
#
# SPDX-License-Identifier: MIT OR Apache-2.0

# shellcheck shell=bash
# shellcheck disable=SC2034
[[ ${_STD_TERM_LOADED-} == 1 ]] && return 0
_STD_TERM_LOADED=1

STD_COLOR_MODE=${STD_COLOR_MODE:-auto}
STD_C_RESET='' STD_C_BOLD='' STD_C_RED='' STD_C_GREEN='' STD_C_YELLOW='' STD_C_BLUE='' STD_C_DIM=''

std::term::init_color()
{
  local on=0
  case $STD_COLOR_MODE in
    always) on=1 ;;
    never) on=0 ;;
    *)
      if [[ -t 2 && -z ${NO_COLOR-} && ${TERM-} != dumb ]]; then
        on=1
      fi
      ;;
  esac
  if ((on)); then
    STD_C_RESET=$'\e[0m' STD_C_BOLD=$'\e[1m' STD_C_DIM=$'\e[2m'
    STD_C_RED=$'\e[31m' STD_C_GREEN=$'\e[32m' STD_C_YELLOW=$'\e[33m' STD_C_BLUE=$'\e[34m'
  else
    STD_C_RESET='' STD_C_BOLD='' STD_C_DIM='' STD_C_RED='' STD_C_GREEN='' STD_C_YELLOW='' STD_C_BLUE=''
  fi
}
