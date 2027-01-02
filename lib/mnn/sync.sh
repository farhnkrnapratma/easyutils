# SPDX-FileCopyrightText: 2026 Farhan Kurnia Pratama
#
# SPDX-License-Identifier: MIT OR Apache-2.0

# shellcheck shell=bash
# shellcheck disable=SC2034
[[ ${_MNN_SYNC_LOADED-} == 1 ]] && return 0
_MNN_SYNC_LOADED=1

mnn::sync::env_noninteractive()
{
  export GIT_TERMINAL_PROMPT=0
  export GIT_SSH_COMMAND="ssh -o BatchMode=yes"
  export GIT_CONFIG_NOSYSTEM=1
}

mnn::sync::vcs_argv()
{
  local vcs=$1 op=$2 path=$3 dry=${4:-0}
  _SYNC_ARGV=()
  _SYNC_FOLLOW=()
  _SYNC_SKIP=
  case $vcs in
    git)
      if [[ $op == fetch ]]; then
        _SYNC_ARGV=(git -c core.hooksPath=/dev/null -C "$path" fetch --prune --quiet)
      else
        _SYNC_ARGV=(git -c core.hooksPath=/dev/null -C "$path" pull --ff-only --quiet)
      fi
      ;;
    svn)
      _SYNC_ARGV=(svn update --non-interactive --quiet -- "$path")
      ;;
    hg)
      _SYNC_ARGV=(hg -R "$path" pull --quiet)
      if [[ $op == pull ]]; then
        _SYNC_FOLLOW=(hg -R "$path" update --quiet)
      fi
      ;;
    fossil)
      _SYNC_ARGV=(fossil --chdir "$path" pull)
      if [[ $op == pull ]]; then
        _SYNC_FOLLOW=(fossil --chdir "$path" update)
      fi
      ;;
    *)
      _SYNC_SKIP="unknown vcs: $vcs"
      return 1
      ;;
  esac
  if ((dry)) && [[ $vcs == svn ]]; then
    _SYNC_ARGV=(svn status --quiet -- "$path")
  fi
}

mnn::sync::worktree_clean()
{
  local vcs=$1 path=$2 out
  case $vcs in
    git) out=$(git -C "$path" status --porcelain 2> /dev/null) || return 1 ;;
    hg) out=$(hg -R "$path" status 2> /dev/null) || return 1 ;;
    svn)
      svn info -- "$path" > /dev/null 2>&1 || return 1
      out=$(svn status -- "$path" 2> /dev/null) || return 1
      ;;
    fossil) out=$(fossil --chdir "$path" changes 2> /dev/null) || return 1 ;;
    *) return 1 ;;
  esac
  [[ -z $out ]]
}

mnn::sync::git_relation()
{
  local path=$1
  if ! git -C "$path" rev-parse --verify --quiet '@{u}' > /dev/null 2>&1; then
    _SYNC_REL=no-upstream
  elif git -C "$path" merge-base --is-ancestor '@{u}' HEAD 2> /dev/null; then
    _SYNC_REL=current
  elif git -C "$path" merge-base --is-ancestor HEAD '@{u}' 2> /dev/null; then
    _SYNC_REL=behind
  else
    _SYNC_REL=diverged
  fi
}

mnn::sync::rsync_argv()
{
  local source=$1 dest=$2 delete=$3 dry=$4
  shift 4
  local extra
  for extra in "$@"; do
    case $extra in
      -e | --rsh | -e* | --rsh=* | --rsync-path | --rsync-path=* | --remove-source-files | --remove-sent-files | --write-batch* | --read-batch*)
        _SYNC_SKIP="rsync argument not allowed: $extra"
        return 1
        ;;
    esac
  done
  _SYNC_ARGV=(rsync -a --partial)
  if ((delete)); then
    _SYNC_ARGV+=(--delete)
  fi
  if ((dry)); then
    _SYNC_ARGV+=(-n --itemize-changes)
  fi
  _SYNC_ARGV+=("$@")
  _SYNC_ARGV+=(-- "$source" "$dest")
}
