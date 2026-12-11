# SPDX-FileCopyrightText: 2026 Farhan Kurnia Pratama
#
# SPDX-License-Identifier: MIT OR Apache-2.0

# shellcheck shell=bash
# shellcheck disable=SC2034
[[ ${_MNN_SCHEDULE_LOADED-} == 1 ]] && return 0
_MNN_SCHEDULE_LOADED=1
std::core::import config

_SCH_DAYS=(Sun Mon Tue Wed Thu Fri Sat)

mnn::schedule::parse_dates()
{
  local expr=$1 dow day h m
  _SCH_KIND=
  _SCH_H=0
  _SCH_M=0
  _SCH_DOW=()
  _SCH_DOM=0
  case $expr in
    hourly | daily | weekly | monthly | yearly)
      _SCH_KIND=$expr
      return 0
      ;;
  esac
  if [[ $expr =~ ^([0-2][0-9]):([0-5][0-9])$ ]]; then
    h=$((10#${BASH_REMATCH[1]}))
    m=$((10#${BASH_REMATCH[2]}))
    ((h <= 23)) || return 1
    _SCH_KIND=daily-at
    _SCH_H=$h
    _SCH_M=$m
    return 0
  fi
  if [[ $expr =~ ^\*-\*-\*\ ([0-2][0-9]):([0-5][0-9])$ ]]; then
    h=$((10#${BASH_REMATCH[1]}))
    m=$((10#${BASH_REMATCH[2]}))
    ((h <= 23)) || return 1
    _SCH_KIND=daily-at
    _SCH_H=$h
    _SCH_M=$m
    return 0
  fi
  if [[ $expr =~ ^\*-\*-([0-3][0-9])\ ([0-2][0-9]):([0-5][0-9])$ ]]; then
    day=$((10#${BASH_REMATCH[1]}))
    h=$((10#${BASH_REMATCH[2]}))
    m=$((10#${BASH_REMATCH[3]}))
    ((day >= 1 && day <= 31 && h <= 23)) || return 1
    _SCH_KIND=monthly-at
    _SCH_DOM=$day
    _SCH_H=$h
    _SCH_M=$m
    return 0
  fi
  if [[ $expr =~ ^([A-Za-z]{3}(,[A-Za-z]{3})*)\ ([0-2][0-9]):([0-5][0-9])$ ]]; then
    local -a names
    IFS=, read -r -a names <<< "${BASH_REMATCH[1]}"
    h=$((10#${BASH_REMATCH[3]}))
    m=$((10#${BASH_REMATCH[4]}))
    ((h <= 23)) || return 1
    for dow in "${names[@]}"; do
      day=$(_sched_day_index "$dow") || return 1
      _SCH_DOW+=("$day")
    done
    _SCH_KIND=weekly-at
    _SCH_H=$h
    _SCH_M=$m
    return 0
  fi
  return 1
}

_sched_day_index()
{
  local i
  for i in 0 1 2 3 4 5 6; do
    if [[ ${1,,} == "${_SCH_DAYS[i],,}" ]]; then
      printf '%s' "$i"
      return 0
    fi
  done
  return 1
}

mnn::schedule::systemd_calendar()
{
  local expr=$1 d i
  local -a names=()
  mnn::schedule::parse_dates "$expr" || return 1
  case $_SCH_KIND in
    hourly | daily | weekly | monthly | yearly) _SCH_CAL=$_SCH_KIND ;;
    daily-at) printf -v _SCH_CAL '*-*-* %02d:%02d:00' "$_SCH_H" "$_SCH_M" ;;
    monthly-at) printf -v _SCH_CAL '*-*-%02d %02d:%02d:00' "$_SCH_DOM" "$_SCH_H" "$_SCH_M" ;;
    weekly-at)
      for d in "${_SCH_DOW[@]}"; do
        names+=("${_SCH_DAYS[d]}")
      done
      i=$(
        IFS=,
        printf '%s' "${names[*]}"
      )
      printf -v _SCH_CAL '%s *-*-* %02d:%02d:00' "$i" "$_SCH_H" "$_SCH_M"
      ;;
  esac
}
mnn::schedule::cron_fields()
{
  local expr=$1 d list=''
  mnn::schedule::parse_dates "$expr" || return 1
  case $_SCH_KIND in
    hourly) _SCH_CRON='0 * * * *' ;;
    daily) _SCH_CRON='0 0 * * *' ;;
    weekly) _SCH_CRON='0 0 * * 0' ;;
    monthly) _SCH_CRON='0 0 1 * *' ;;
    yearly) _SCH_CRON='0 0 1 1 *' ;;
    daily-at) _SCH_CRON="$_SCH_M $_SCH_H * * *" ;;
    monthly-at) _SCH_CRON="$_SCH_M $_SCH_H $_SCH_DOM * *" ;;
    weekly-at)
      for d in "${_SCH_DOW[@]}"; do
        list+="${list:+,}$d"
      done
      _SCH_CRON="$_SCH_M $_SCH_H * * $list"
      ;;
  esac
}

mnn::schedule::duration_seconds()
{
  std::config::duration_seconds "$1" && _SCH_SECS=$_CFG_SECONDS || return 1
}

mnn::schedule::next_due()
{
  local kind=$1 now=$2 h=$3 m=$4 dom=$5 dow_list=$6 i day t dow
  local -a dows=()
  local at
  if [[ -n $dow_list ]]; then
    IFS=, read -r -a dows <<< "$dow_list"
  fi
  printf -v at '%02d:%02d' "$h" "$m"
  case $kind in
    hourly)
      _SCH_NEXT=$(((now / 3600 + 1) * 3600))
      ;;
    daily-at | daily)
      day=$(date -d "@$now" +%Y-%m-%d) || return 1
      t=$(date -d "$day $at" +%s) || return 1
      if ((t <= now)); then
        t=$((t + 86400))
      fi
      _SCH_NEXT=$t
      ;;
    weekly-at)
      for ((i = 0; i <= 7; i++)); do
        t=$((now + i * 86400))
        day=$(date -d "@$t" +%Y-%m-%d) || return 1
        dow=$(date -d "@$t" +%w) || return 1
        local found=0 dw
        for dw in "${dows[@]}"; do
          ((dw == dow)) && found=1
        done
        ((found)) || continue
        local at_t
        at_t=$(date -d "$day $at" +%s) || return 1
        if ((at_t > now)); then
          _SCH_NEXT=$at_t
          return 0
        fi
      done
      return 1
      ;;
    monthly-at)
      printf -v dom '%02d' "$dom"
      for ((i = 0; i <= 62; i++)); do
        t=$((now + i * 86400))
        day=$(date -d "@$t" +%Y-%m-%d) || return 1
        if [[ ${day#*-*-} == "$dom" ]]; then
          local month_day at_t
          month_day="${day%-*}-$dom"
          at_t=$(date -d "$month_day $at" +%s 2> /dev/null) || continue
          if ((at_t > now)); then
            _SCH_NEXT=$at_t
            return 0
          fi
        fi
      done
      return 1
      ;;
    yearly)
      day=$(date -d "@$now" +%Y) || return 1
      t=$(date -d "$((day + 1))-01-01 00:00:00" +%s) || return 1
      _SCH_NEXT=$t
      ;;
    *) return 1 ;;
  esac
}
mnn::schedule::state_dir()
{
  printf '%s' "$1/jobs"
}

mnn::schedule::write_state()
{
  local file=$1 key
  shift
  local tmp="$file.tmp.$$"
  : > "$tmp"
  for key in "$@"; do
    printf '%s\n' "$key" >> "$tmp"
  done
  mv -f -- "$tmp" "$file"
}
