# SPDX-FileCopyrightText: 2026 Farhan Kurnia Pratama
#
# SPDX-License-Identifier: MIT OR Apache-2.0

# shellcheck shell=bash
# shellcheck disable=SC2034
[[ ${_STD_FS_LOADED-} == 1 ]] && return 0
_STD_FS_LOADED=1
std::core::import cli log

_STD_TMP=()
_STD_TMP_OUT=

std::fs::mktemp()
{
  local dir=$1 tmp
  tmp=$(mktemp -- "$dir/.$STD_TOOL.XXXXXX") || return 1
  _STD_TMP+=("$tmp")
  _STD_TMP_OUT=$tmp
}

std::fs::tmpfile()
{
  local tmp
  tmp=$(mktemp -- "${TMPDIR:-/tmp}/$STD_TOOL.XXXXXX") || return 1
  _STD_TMP+=("$tmp")
  _STD_TMP_OUT=$tmp
}

std::fs::tmpdir()
{
  local tmp
  tmp=$(mktemp -d -- "${TMPDIR:-/tmp}/$STD_TOOL.XXXXXX") || return 1
  _STD_TMP+=("$tmp")
  _STD_TMP_OUT=$tmp
}

std::fs::require_owned_dir()
{
  local dir=$1 mode
  [[ ! -L $dir ]] || std::cli::die "refusing symlinked directory: $dir"
  [[ -d $dir ]] || std::cli::die "not a directory: $dir"
  [[ -O $dir ]] || std::cli::die "directory is not owned by you: $dir"
  mode=$(stat -c '%a' -- "$dir" 2> /dev/null || stat -f '%Lp' -- "$dir")
  if ((8#$mode & 022)); then
    std::cli::die "directory is writable by group or others: $dir ($mode)"
  fi
}

std::fs::ensure_private_dir()
{
  local dir=$1
  if [[ -L $dir ]]; then
    std::cli::die "refusing symlinked directory: $dir"
  fi
  if [[ -e $dir ]]; then
    std::fs::require_owned_dir "$dir"
    return 0
  fi
  if ((STD_DRY_RUN)); then
    std::log::dry "create directory $dir (mode 700)"
    return 0
  fi
  (umask 077 && mkdir -p -- "$dir") || std::cli::die "cannot create directory: $dir"
}
