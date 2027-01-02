# SPDX-FileCopyrightText: 2026 Farhan Kurnia Pratama
#
# SPDX-License-Identifier: MIT OR Apache-2.0

# shellcheck shell=bash
# shellcheck disable=SC2034
[[ ${_STD_VERSION_LOADED-} == 1 ]] && return 0
_STD_VERSION_LOADED=1

EASYUTILS_VERSION=0.1.0-alpha.20270104.1

std::version::print()
{
  printf '%s (easyutils) %s\n' "$STD_TOOL" "$EASYUTILS_VERSION"
}
