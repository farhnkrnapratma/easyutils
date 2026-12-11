# SPDX-FileCopyrightText: 2026 Farhan Kurnia Pratama
#
# SPDX-License-Identifier: MIT OR Apache-2.0

# shellcheck shell=bash
# shellcheck disable=SC2034
[[ ${_STD_XDG_LOADED-} == 1 ]] && return 0
_STD_XDG_LOADED=1
std::core::import log

std::xdg::warn_legacy()
{
  local state_dir=$1 config_dir=$2 f
  for f in "$config_dir/config" "$state_dir/rnm-rollback.sh"; do
    if [[ -e $f ]]; then
      std::log::warn "legacy file ignored, remove it when you are done: $f"
    fi
  done
}
