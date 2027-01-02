# SPDX-FileCopyrightText: 2026 Farhan Kurnia Pratama
#
# SPDX-License-Identifier: MIT OR Apache-2.0

# shellcheck shell=bash
# shellcheck disable=SC2034
[[ ${_STD_TERM_LOADED-} == 1 ]] && return 0
_STD_TERM_LOADED=1

STD_COLOR_MODE=${STD_COLOR_MODE:-auto}
STD_C_RESET='' STD_C_BOLD='' STD_C_RED='' STD_C_GREEN='' STD_C_YELLOW='' STD_C_BLUE='' STD_C_DIM=''
STD_UTF8=0
STD_SYM_OK=+ STD_SYM_ERR=x STD_SYM_WARN=! STD_SYM_SKIP=-

std::term::safe()
{
  local -n _sts_out=$1
  if [[ $2 == *[[:cntrl:]]* ]]; then
    printf -v _sts_out '%q' "$2"
  else
    _sts_out=$2
  fi
}

std::term::show()
{
  local shown
  std::term::safe shown "$1"
  printf '%s' "$shown"
}

std::term::init_symbols()
{
  case $STD_USER_LOCALE in
    *[Uu][Tt][Ff]-8* | *[Uu][Tt][Ff]8*)
      if LC_ALL=$STD_USER_LOCALE true 2> /dev/null; then
        STD_UTF8=1
        STD_SYM_OK='✓' STD_SYM_ERR='×' STD_SYM_WARN='!' STD_SYM_SKIP='-'
      fi
      ;;
  esac
}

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
  std::term::init_symbols
  if [[ -z ${STD_PRETTY-} ]]; then
    if [[ -t 2 && ${TERM-} != dumb ]]; then
      STD_PRETTY=1
    else
      STD_PRETTY=0
    fi
  fi
}
