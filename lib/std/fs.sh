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

std::fs::exists()
{
  [[ -e $1 || -L $1 ]]
}

std::fs::mode()
{
  stat -c '%a' -- "$1" 2> /dev/null || stat -f '%Lp' -- "$1" 2> /dev/null
}

std::fs::shared_writable()
{
  local mode gid members
  mode=$(std::fs::mode "$1") || return 1
  ((8#$mode & 002)) && return 0
  ((8#$mode & 020)) || return 1
  gid=$(stat -c '%g' -- "$1" 2> /dev/null || stat -f '%g' -- "$1" 2> /dev/null) || return 0
  [[ $gid == "$(id -g)" && $(id -gn) == "$(id -un)" ]] || return 0
  # A user private group (umask 002 on Debian and Ubuntu) is safe only if nobody else is in it.
  members=$(getent group "$gid" 2> /dev/null) || return 0
  members=${members##*:}
  [[ -n $members && $members != "$(id -un)" ]]
}

std::fs::shared_access()
{
  local mode
  mode=$(std::fs::mode "$1") || return 1
  ((8#$mode & 077))
}

# std::fs::unsafe_reason VAR PATH: why PATH is not safe to trust, or empty.
std::fs::unsafe_reason()
{
  local -n _fur_out=$1
  local path=$2
  _fur_out=
  if [[ -L $path ]]; then
    _fur_out='is a symlink'
  elif [[ ! -f $path || ! -r $path ]]; then
    _fur_out='is not a readable file'
  elif [[ ! -O $path ]]; then
    _fur_out='is not owned by you'
  elif std::fs::shared_writable "$path"; then
    _fur_out='is writable by group or others'
  fi
}

std::fs::require_owned_dir()
{
  local dir=$1
  [[ ! -L $dir ]] || std::cli::die "refusing symlinked directory: $dir"
  [[ -d $dir ]] || std::cli::die "not a directory: $dir"
  [[ -O $dir ]] || std::cli::die "directory is not owned by you: $dir"
  if std::fs::shared_writable "$dir"; then
    std::cli::die "directory is writable by group or others: $dir ($(std::fs::mode "$dir"))"
  fi
}

std::fs::create_new()
{
  local path=$1 mode=$2 tmp
  [[ ! -L $path ]] || std::cli::die "refusing symlink: $path"
  [[ ! -e $path ]] || return 1
  std::fs::mktemp "${path%/*}" || std::cli::die "cannot create a temporary file next to $path"
  tmp=$_STD_TMP_OUT
  cat > "$tmp" || std::cli::die "cannot write $tmp"
  chmod "$mode" -- "$tmp" || std::cli::die "cannot set mode $mode on $tmp"
  ln -- "$tmp" "$path" 2> /dev/null || return 1
  rm -f -- "$tmp"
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
