# SPDX-FileCopyrightText: 2026 Farhan Kurnia Pratama
#
# SPDX-License-Identifier: MIT OR Apache-2.0

# shellcheck shell=bash
# shellcheck disable=SC2034
[[ ${_STD_XDG_LOADED-} == 1 ]] && return 0
_STD_XDG_LOADED=1
std::core::import log cli

_std_xdg_base()
{
  local name=$1 fallback=$2 value
  value=${!name-}
  if [[ -z $value ]]; then
    [[ -n ${HOME-} && $HOME == /* ]] || std::cli::die "HOME must be set to an absolute path"
    value=$HOME/$fallback
  fi
  [[ $value == /* ]] || std::cli::die "$name must be an absolute path: $value"
  [[ $value != *"/../"* && $value != */.. ]] || std::cli::die "$name must not contain ..: $value"
  printf '%s\n' "${value%/}"
}

std::xdg::config_home()
{
  _std_xdg_base XDG_CONFIG_HOME .config
}

std::xdg::data_home()
{
  _std_xdg_base XDG_DATA_HOME .local/share
}

std::xdg::state_home()
{
  _std_xdg_base XDG_STATE_HOME .local/state
}

std::xdg::config_file()
{
  printf '%s/easyutils/%s.toml\n' "$(std::xdg::config_home)" "${1:-$STD_TOOL}"
}

std::xdg::state_dir()
{
  printf '%s/easyutils/%s\n' "$(std::xdg::state_home)" "${1:-$STD_TOOL}"
}

std::xdg::migrate()
{
  local old=$1 new=$2 parent
  [[ -e $old || -L $old ]] || return 0
  [[ -e $new || -L $new ]] && return 0
  if [[ -L $old ]]; then
    std::log::warn "not migrating symlink $old; move it to $new yourself"
    return 0
  fi
  parent=${new%/*}
  (umask 077 && mkdir -p -- "$parent") || std::cli::die "cannot create $parent"
  if mv -n -- "$old" "$new" 2> /dev/null && [[ -e $new && ! -e $old ]]; then
    std::log::info "moved $old to $new"
  else
    std::log::warn "could not move $old to $new; move it yourself"
  fi
}

std::xdg::migrate_legacy()
{
  local tool=${1:-$STD_TOOL} config_home state_home
  config_home=$(std::xdg::config_home)
  state_home=$(std::xdg::state_home)
  std::xdg::migrate "$config_home/$tool/config.toml" "$config_home/easyutils/$tool.toml"
  if [[ -d $state_home/$tool && ! -L $state_home/$tool ]]; then
    std::xdg::migrate "$state_home/$tool" "$state_home/easyutils/$tool"
  fi
  rmdir -- "$config_home/$tool" 2> /dev/null || true
}

std::xdg::warn_legacy()
{
  local state_dir=$1 config_dir=$2 f
  for f in "$config_dir/config" "$state_dir/rnm-rollback.sh"; do
    if [[ -e $f ]]; then
      std::log::warn "legacy file ignored, remove it when you are done: $f"
    fi
  done
}
