# SPDX-FileCopyrightText: 2026 Farhan Kurnia Pratama
#
# SPDX-License-Identifier: MIT OR Apache-2.0

# shellcheck shell=bash
# shellcheck disable=SC2034
[[ ${_STD_SELF_LOADED-} == 1 ]] && return 0
_STD_SELF_LOADED=1
std::core::import fs log cli

std::self::install()
{
  local script=$1 bin=$2 libsrc=$3 libdst=$4 f
  shift 4
  if ((STD_DRY_RUN)); then
    std::log::dry "install $script -> $bin"
    std::log::dry "install library from $libsrc -> $libdst"
    return 0
  fi
  std::fs::install_file "$script" "$bin" 755
  mkdir -p -- "$libdst" || std::cli::die "cannot create $libdst"
  for f in "$@"; do
    std::fs::install_file "$libsrc/$f.sh" "$libdst/$f.sh" 644
  done
  std::log::ok "installed $bin"
}

std::self::uninstall()
{
  local bin=$1 libdst=$2
  if ((STD_DRY_RUN)); then
    std::log::dry "remove $bin and $libdst"
    return 0
  fi
  rm -f -- "$bin"
  rm -rf -- "$libdst"
  std::log::ok "uninstalled $bin"
}
