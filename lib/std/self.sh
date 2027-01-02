# SPDX-FileCopyrightText: 2026 Farhan Kurnia Pratama
#
# SPDX-License-Identifier: MIT OR Apache-2.0

# shellcheck shell=bash
# shellcheck disable=SC2034
[[ ${_STD_SELF_LOADED-} == 1 ]] && return 0
_STD_SELF_LOADED=1
std::core::import log cli

std::self::root()
{
  printf '%s\n' "${STD_LIB%/lib}"
}

# Must equal the prefix install.sh --system uses; tests/std/test_self.sh checks it.
STD_SELF_SYSTEM_PREFIX=/usr/local

# Only install.sh --system leaves a root-owned tree at /usr/local; root alone does not make an install a system one.
std::self::system_install()
{
  local base=$1 owner
  [[ $base == "$STD_SELF_SYSTEM_PREFIX/share/easyutils" ]] || return 1
  owner=$(stat -c '%u' -- "$base" 2> /dev/null || stat -f '%u' -- "$base" 2> /dev/null) || return 1
  [[ $owner == 0 ]]
}

std::self::run()
{
  local action=$1 root base prefix installer
  shift
  case $action in
    update | uninstall | purge) ;;
    *) std::cli::usage_die "unknown self action: $action" ;;
  esac
  root=$(std::self::root)
  case $root in
    /nix/store/*) std::cli::die "easyutils is managed by Nix; change it through your Nix configuration" ;;
  esac
  if [[ -e $root/.git ]]; then
    std::cli::die "running from a checkout ($root); use git pull, or install it with install.sh"
  fi
  [[ $root == */share/easyutils/versions/* ]] \
    || std::cli::die "$root was not installed by install.sh; update it the way you installed it"
  base=${root%/versions/*}
  prefix=${base%/share/easyutils}
  installer=$base/current/install.sh
  [[ -f $installer && ! -L $installer ]] || std::cli::die "installer not found: $installer"
  local args=("$action" --prefix "$prefix")
  std::self::system_install "$base" && args=("$action" --system)
  ((STD_DRY_RUN)) && args+=(--dry-run)
  exec bash -- "$installer" "${args[@]}" "$@"
}
