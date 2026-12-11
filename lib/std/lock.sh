# SPDX-FileCopyrightText: 2026 Farhan Kurnia Pratama
#
# SPDX-License-Identifier: MIT OR Apache-2.0

# shellcheck shell=bash
# shellcheck disable=SC2034
[[ ${_STD_LOCK_LOADED-} == 1 ]] && return 0
_STD_LOCK_LOADED=1
std::core::import cli

_STD_LOCK_DIR=
_STD_LOCK_FD=

std::lock::try()
{
  local file=$1
  if command -v flock > /dev/null 2>&1; then
    exec 9>> "$file" || std::cli::die "cannot open lock file: $file"
    if ! flock -n 9; then
      exec 9>&-
      return 1
    fi
    _STD_LOCK_FD=9
    return 0
  fi
  local dir=$file.d pid
  if mkdir -- "$dir" 2> /dev/null; then
    printf '%s\n' "$$" > "$dir/pid"
    _STD_LOCK_DIR=$dir
    return 0
  fi
  pid=$(cat -- "$dir/pid" 2> /dev/null || true)
  if [[ -n $pid ]] && ! kill -0 "$pid" 2> /dev/null; then
    rm -rf -- "$dir"
    mkdir -- "$dir" || std::cli::die "cannot take lock: $dir"
    printf '%s\n' "$$" > "$dir/pid"
    _STD_LOCK_DIR=$dir
    return 0
  fi
  return 1
}

std::lock::acquire()
{
  local file=$1
  std::lock::try "$file" || std::cli::die "another $STD_TOOL process holds the lock: $file"
}

std::lock::release()
{
  local rc=0
  if [[ -n $_STD_LOCK_FD ]]; then
    flock -u "$_STD_LOCK_FD" || rc=$?
    exec 9>&-
    _STD_LOCK_FD=
  fi
  if [[ -n $_STD_LOCK_DIR ]]; then
    rm -rf -- "$_STD_LOCK_DIR" || rc=$?
    _STD_LOCK_DIR=
  fi
  return "$rc"
}
