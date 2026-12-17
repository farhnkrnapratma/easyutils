# SPDX-FileCopyrightText: 2026 Farhan Kurnia Pratama
#
# SPDX-License-Identifier: MIT OR Apache-2.0

# shellcheck shell=bash
# shellcheck disable=SC2034
[[ ${_STD_CORE_LOADED-} == 1 ]] && return 0
_STD_CORE_LOADED=1

STD_LIB=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
STD_TOOL=${STD_TOOL:-tool}
STD_DRY_RUN=${STD_DRY_RUN:-0}
STD_USER_LOCALE=${STD_USER_LOCALE-${LC_ALL:-${LC_CTYPE:-${LANG:-}}}}
declare -gA _STD_IMPORTED=([core]=1)

std::core::import()
{
  local mod
  for mod; do
    [[ -n ${_STD_IMPORTED[$mod]-} ]] && continue
    [[ $mod =~ ^[a-z]+(/[a-z]+)?$ ]] || {
      printf '%s: invalid module name: %s\n' "$STD_TOOL" "$mod" >&2
      exit 1
    }
    _STD_IMPORTED[$mod]=1
    if [[ $mod == */* ]]; then
      # shellcheck source=/dev/null
      source -- "$STD_LIB/$mod.sh" || exit 1
    else
      # shellcheck source=/dev/null
      source -- "$STD_LIB/std/$mod.sh" || exit 1
    fi
  done
}
