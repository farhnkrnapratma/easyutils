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

_std_lock_token()
{
  local pid=$1 start
  start=$(ps -o lstart= -p "$pid" 2> /dev/null) || return 1
  [[ -n $start ]] || return 1
  printf '%s %s\n' "$pid" "${start//[[:space:]]/_}"
}

_std_lock_holder_alive()
{
  local token=$1 pid current
  pid=${token%% *}
  [[ $pid =~ ^[0-9]+$ ]] || return 1
  current=$(_std_lock_token "$pid") || return 1
  [[ $current == "$token" ]]
}

_std_lock_claim()
{
  _std_lock_token "$$" > "$1/owner" || std::cli::die "cannot record lock owner: $1"
  _STD_LOCK_DIR=$1
}

# shortcut: without flock (stock macOS) two processes can rarely take over the
# same stale lock at once; flock is used whenever it is installed.
std::lock::try()
{
  local file=$1 dir token stale fd
  if command -v flock > /dev/null 2>&1; then
    exec {fd}>> "$file" || std::cli::die "cannot open lock file: $file"
    if ! flock -n "$fd"; then
      exec {fd}>&-
      return 1
    fi
    _STD_LOCK_FD=$fd
    return 0
  fi
  dir=$file.d
  if mkdir -- "$dir" 2> /dev/null; then
    _std_lock_claim "$dir"
    return 0
  fi
  token=$(cat -- "$dir/owner" 2> /dev/null || true)
  if [[ -z $token ]] || _std_lock_holder_alive "$token"; then
    return 1
  fi
  stale=$dir.stale.$$.$RANDOM
  mv -- "$dir" "$stale" 2> /dev/null || return 1
  if [[ $(cat -- "$stale/owner" 2> /dev/null || true) != "$token" ]]; then
    mv -- "$stale" "$dir" 2> /dev/null || std::lock::_discard "$stale"
    return 1
  fi
  std::lock::_discard "$stale"
  mkdir -- "$dir" 2> /dev/null || return 1
  _std_lock_claim "$dir"
}

std::lock::_discard()
{
  rm -f -- "$1/owner"
  rmdir -- "$1" 2> /dev/null || true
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
    exec {_STD_LOCK_FD}>&-
    _STD_LOCK_FD=
  fi
  if [[ -n $_STD_LOCK_DIR ]]; then
    std::lock::_discard "$_STD_LOCK_DIR"
    [[ ! -e $_STD_LOCK_DIR ]] || rc=1
    _STD_LOCK_DIR=
  fi
  return "$rc"
}
