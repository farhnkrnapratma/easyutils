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
  ((STD_DRY_RUN)) && args+=(--dry-run)
  exec bash -- "$installer" "${args[@]}" "$@"
}
