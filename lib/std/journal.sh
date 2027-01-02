# SPDX-FileCopyrightText: 2026 Farhan Kurnia Pratama
#
# SPDX-License-Identifier: MIT OR Apache-2.0

# shellcheck shell=bash
# shellcheck disable=SC2034,SC2004
[[ ${_STD_JOURNAL_LOADED-} == 1 ]] && return 0
_STD_JOURNAL_LOADED=1

_jesc()
{
  local s=$1
  s=${s//%/%25}
  s=${s//$'\t'/%09}
  s=${s//$'\n'/%0A}
  s=${s//$'\r'/%0D}
  _JESC=$s
}

_junesc()
{
  local s=$1
  s=${s//%0D/$'\r'}
  s=${s//%0A/$'\n'}
  s=${s//%09/$'\t'}
  s=${s//%25/%}
  _JUNESC=$s
}

std::journal::open_new()
{
  local dir=$1 stamp
  printf -v stamp '%(%Y%m%d-%H%M%S)T' -1
  _JOURNAL_PATH=$dir/$stamp-$$.jnl
  (umask 077 && : > "$_JOURNAL_PATH") || return 1
  exec {_JOURNAL_FD}>> "$_JOURNAL_PATH" || return 1
}

std::journal::open_append()
{
  local path=$1
  _JOURNAL_PATH=$path
  if [[ -s $path ]] && [[ $(tail -c 1 -- "$path" | od -An -c | tr -d ' ') != '\n' ]]; then
    printf '\n' >> "$path"
  fi
  exec {_JOURNAL_FD}>> "$path" || return 1
}

std::journal::close()
{
  if [[ -n ${_JOURNAL_FD-} ]]; then
    exec {_JOURNAL_FD}>&-
    unset _JOURNAL_FD
  fi
}

std::journal::put()
{
  local tag=$1 field line='' f
  shift
  for f; do
    _jesc "$f"
    line+=$'\t'$_JESC
  done
  printf '%s%s\n' "$tag" "$line" >&"$_JOURNAL_FD"
}

std::journal::sync()
{
  if command -v sync > /dev/null 2>&1; then
    sync -- "$_JOURNAL_PATH" 2> /dev/null || sync
  fi
}

std::journal::read()
{
  local file=$1 line tag rest field
  local -a fields
  local n=0
  JOURNAL_HEADER=()
  JOURNAL_SRC=()
  JOURNAL_DST=()
  JOURNAL_TMP=()
  JOURNAL_KIND=()
  JOURNAL_INO=()
  JOURNAL_STATE=()
  JOURNAL_ORDER=()
  JOURNAL_FOOTER=
  JOURNAL_ERROR=
  local -a lines=()
  if [[ ! -f $file ]]; then
    JOURNAL_ERROR="not a regular file: $file"
    return 1
  fi
  mapfile -t lines < "$file"
  local last_has_newline=1
  if [[ -s $file ]] && [[ $(tail -c 1 -- "$file" | od -An -c | tr -d ' ') != '\n' ]]; then
    last_has_newline=0
  fi
  local total=${#lines[@]}
  local idx
  for ((idx = 0; idx < total; idx++)); do
    line=${lines[idx]}
    if ((idx == total - 1 && last_has_newline == 0)); then
      break
    fi
    tag=${line%%$'\t'*}
    rest=
    if [[ $line == *$'\t'* ]]; then
      rest=${line#*$'\t'}
    fi
    fields=()
    while [[ -n $rest ]]; do
      field=${rest%%$'\t'*}
      _junesc "$field"
      fields+=("$_JUNESC")
      if [[ $rest == *$'\t'* ]]; then
        rest=${rest#*$'\t'}
      else
        rest=
      fi
    done
    case $tag in
      P | S | T | D | R)
        if ! [[ ${fields[0]-} =~ ^[0-9]+$ ]]; then
          JOURNAL_ERROR="corrupt record in $file: $tag ${fields[0]-}"
          return 1
        fi
        ;;
    esac
    case $tag in
      RNMJ)
        JOURNAL_HEADER=("${fields[@]}")
        ;;
      P)
        local seq=${fields[0]}
        JOURNAL_ORDER+=("$seq")
        JOURNAL_KIND[seq]=${fields[1]}
        JOURNAL_SRC[seq]=${fields[2]}
        JOURNAL_DST[seq]=${fields[3]}
        JOURNAL_TMP[seq]=${fields[4]}
        JOURNAL_INO[seq]=${fields[5]}
        JOURNAL_STATE[seq]=planned
        ;;
      S)
        JOURNAL_STATE[${fields[0]}]=started
        ;;
      T)
        JOURNAL_STATE[${fields[0]}]=temp
        ;;
      D)
        JOURNAL_STATE[${fields[0]}]="done"
        ;;
      R)
        JOURNAL_STATE[${fields[0]}]=restored-${fields[1]}
        ;;
      E | X)
        JOURNAL_FOOTER=$tag${fields[0]:+ ${fields[0]}}
        ;;
      *)
        JOURNAL_ERROR="unknown record in $file: $tag"
        return 1
        ;;
    esac
    n=$((n + 1))
  done
  if ((${#JOURNAL_HEADER[@]} == 0)); then
    JOURNAL_ERROR="missing header: $file"
    return 1
  fi
  return 0
}
