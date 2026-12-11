# SPDX-FileCopyrightText: 2026 Farhan Kurnia Pratama
#
# SPDX-License-Identifier: MIT OR Apache-2.0

# shellcheck shell=bash
# shellcheck disable=SC2034
[[ ${_STD_NOTIFY_LOADED-} == 1 ]] && return 0
_STD_NOTIFY_LOADED=1

NOTIFY_BACKEND=${NOTIFY_BACKEND:-auto}
NOTIFY_APP=${NOTIFY_APP:-mnn}
NOTIFY_ICON=${NOTIFY_ICON:-software-update-available}
NOTIFY_EXPIRE_MS=${NOTIFY_EXPIRE_MS:-8000}
NOTIFY_TIMEOUT=${NOTIFY_TIMEOUT:-5}

std::notify::sanitize()
{
  local s=$1 max=${2:-200}
  s=$(printf '%s' "$s" | LC_ALL=C tr -d '\000-\010\013-\037\177')
  s=${s//&/and}
  s=${s//</ }
  s=${s//>/ }
  if ((${#s} > max)); then
    s="${s:0:max-1}…"
  fi
  _NOTIFY_CLEAN=$s
}

std::notify::session_bus()
{
  local uid bus
  uid=$(id -u)
  bus=/run/user/$uid/bus
  if [[ -n ${DBUS_SESSION_BUS_ADDRESS-} ]]; then
    return 0
  fi
  if [[ -S $bus && -O $bus ]]; then
    export DBUS_SESSION_BUS_ADDRESS="unix:path=$bus"
    export XDG_RUNTIME_DIR="/run/user/$uid"
    return 0
  fi
  return 1
}

_notify_detect()
{
  local cmd
  if [[ $NOTIFY_BACKEND != auto ]]; then
    _NOTIFY_CHOSEN=$NOTIFY_BACKEND
    return 0
  fi
  case $(uname -s 2> /dev/null) in
    Darwin)
      if command -v osascript > /dev/null 2>&1; then
        _NOTIFY_CHOSEN=osascript
        return 0
      fi
      ;;
  esac
  if [[ -n ${TERMUX_VERSION-} ]] && command -v termux-notification > /dev/null 2>&1; then
    _NOTIFY_CHOSEN=termux
    return 0
  fi
  for cmd in notify-send gdbus kdialog; do
    if command -v "$cmd" > /dev/null 2>&1; then
      case $cmd in
        notify-send) _NOTIFY_CHOSEN=std::notify::send ;;
        gdbus) _NOTIFY_CHOSEN=dbus ;;
        kdialog) _NOTIFY_CHOSEN=kdialog ;;
      esac
      return 0
    fi
  done
  _NOTIFY_CHOSEN=none
}

_notify_argv()
{
  local backend=$1 title=$2 body=$3 urgency=$4 tag=$5
  local urg_num=1
  _NOTIFY_ARGV=()
  case $urgency in
    low) urg_num=0 ;;
    critical) urg_num=2 ;;
  esac
  case $backend in
    std::notify::send)
      _NOTIFY_ARGV=(notify-send --app-name="$NOTIFY_APP" --urgency="$urgency" --expire-time="$NOTIFY_EXPIRE_MS" --icon="$NOTIFY_ICON" -h "string:x-canonical-private-synchronous:$tag" -- "$title" "$body")
      ;;
    dbus)
      _NOTIFY_ARGV=(gdbus call --session --dest org.freedesktop.Notifications --object-path /org/freedesktop/Notifications --method org.freedesktop.Notifications.Notify "$NOTIFY_APP" 0 "$NOTIFY_ICON" "$title" "$body" '[]' "{'urgency': <byte $urg_num>}" "$NOTIFY_EXPIRE_MS")
      ;;
    kdialog)
      _NOTIFY_ARGV=(kdialog --title "$title" --passivepopup "$body" "$((NOTIFY_EXPIRE_MS / 1000))")
      ;;
    osascript)
      local t=${title//\"/\'} b=${body//\"/\'}
      _NOTIFY_ARGV=(osascript -e "display notification \"$b\" with title \"$t\"")
      ;;
    termux)
      _NOTIFY_ARGV=(termux-notification --title "$title" --content "$body")
      ;;
    *)
      _NOTIFY_ARGV=()
      ;;
  esac
}

std::notify::send()
{
  local title body urgency=${1:-low} tag=${2:-mnn}
  local -a cmd=()
  std::notify::sanitize "$3" 120
  title=$_NOTIFY_CLEAN
  std::notify::sanitize "$4" 2000
  body=$_NOTIFY_CLEAN
  _notify_detect
  _notify_argv "$_NOTIFY_CHOSEN" "$title" "$body" "$urgency" "$tag"
  if ((${#_NOTIFY_ARGV[@]} == 0)); then
    return 0
  fi
  if [[ $_NOTIFY_CHOSEN == dbus || $_NOTIFY_CHOSEN == std::notify::send || $_NOTIFY_CHOSEN == kdialog ]]; then
    std::notify::session_bus > /dev/null 2>&1 || true
  fi
  if ((${NOTIFY_DRY_RUN:-0})); then
    printf '%s\n' "${_NOTIFY_ARGV[*]}"
    return 0
  fi
  if command -v timeout > /dev/null 2>&1; then
    timeout "$NOTIFY_TIMEOUT" "${_NOTIFY_ARGV[@]}" > /dev/null 2>&1 || true
  else
    "${_NOTIFY_ARGV[@]}" > /dev/null 2>&1 || true
  fi
}
