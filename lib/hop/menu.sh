# SPDX-FileCopyrightText: 2026 Farhan Kurnia Pratama
#
# SPDX-License-Identifier: MIT OR Apache-2.0

# shellcheck shell=bash
# shellcheck disable=SC2034
[[ ${_HOP_MENU_LOADED-} == 1 ]] && return 0
_HOP_MENU_LOADED=1
std::core::import cli hop/model

# The menu is drawn on /dev/tty (fd 3), so stdout carries only the chosen path.
_hop_menu_colors()
{
  if [[ $STD_COLOR_MODE == never || ($STD_COLOR_MODE == auto && -n ${NO_COLOR-}) ]]; then
    _B='' _N='' _D='' _C='' _Y='' _X='' _BL='' _U=$'\e[4m' _UC=$'\e[4m' _UE=$'\e[24m'
  else
    _B=$'\e[1m' _N=$'\e[22m' _D=$'\e[2m' _C=$'\e[36m' _Y=$'\e[33m' _X=$'\e[39m' _BL=$'\e[34m'
    # The underline is cyan only under the cursor row; terminals without
    # underline colors draw it in the text color.
    _U=$'\e[4m' _UC=$'\e[4;58;5;6m' _UE=$'\e[24;59m'
  fi
}

_hop_menu_hints()
{
  local line='' sep=''
  while (($# >= 2)); do
    line+="$sep$1 $_D$2$_N"
    sep=" $_D•$_N "
    shift 2
  done
  printf '%s\e[K\n' "$line"
}

_hop_menu_render()
{
  local i cursor label
  printf '╭─ %sPick a shell%s %s╮\e[K\n' "$_B" "$_N" "$_rule"
  for i in "${!_names[@]}"; do
    label=$(printf '%-*s' "$((_name_width - 1))" "${_names[i]:1}")
    if ((i == _selected)); then
      cursor="$_C$_B▸$_N$_X"
      if ((_hot[i])); then
        label="$_C$_B$_UC${_names[i]:0:1}$_UE$label$_N$_X"
      else
        label="$_C$_B${_names[i]:0:1}$label$_N$_X"
      fi
    else
      cursor=' '
      if ((_hot[i])); then
        label="$_B$_U${_names[i]:0:1}$_UE$_N$label"
      else
        label="${_names[i]:0:1}$label"
      fi
    fi
    printf '│ %s %s' "$cursor" "$label"
    printf '%*s' "$((_inner - 3 - _name_width - ${#_marks[i]} - 1))" ''
    if [[ -n ${_marks[i]} ]]; then
      ((_is_current[i])) && printf '%s✓%s' "$_BL" "$_X"
      ((_is_current[i] && i == 0)) && printf ' '
      ((i == 0)) && printf '%s•%s' "$_B$_Y" "$_N$_X"
    fi
    printf ' │'
    ((i % 2 == 0 && i / 2 < ${#_legend[@]})) && printf '   %s' "${_legend[i / 2]}"
    printf '\e[K\n'
  done
  printf '╰%s╯\e[K\n\e[K\n' "$_bar"
  _hop_menu_hints '↑/↓' navigate 'a-z/enter' select esc cancel
}

_hop_menu_notice()
{
  printf '\e[1;36m[hop]\e[0m %s\n' "$1" >&3
}

_hop_menu_clear()
{
  printf '\e[%dA\e[J' "$_menu_lines" >&3
}

_hop_menu_cancel()
{
  _hop_menu_clear
  if [[ -n $_current ]]; then
    _hop_menu_notice "Cancelled, staying in $_current"
  else
    _hop_menu_notice "Cancelled"
  fi
  exit 1
}

# hop::menu::list: the installed shells, the default first and the rest A-Z,
# as "NAME PATH" lines.
hop::menu::list()
{
  local name bin path rank
  for name in "${HOP_SHELLS[@]}"; do
    bin=$name
    [[ $name == nushell ]] && bin=nu
    path=$(command -v -- "$bin" 2> /dev/null) || continue
    [[ $path == /* && -x $path ]] || continue
    rank=1
    [[ $name == "$HOP_DEFAULT" ]] && rank=0
    printf '%s %s %s\n' "$rank" "$name" "$path"
  done | LC_ALL=C sort -k1,1n -k2,2 -u | cut -d' ' -f2-
}

hop::menu::tips()
{
  local -n _hmt_out=$1
  local i key
  _hmt_out=()
  for i in "${!HOP_BIND_KEY[@]}"; do
    key=$(hop::model::key_label "${HOP_BIND_KEY[i]}")
    if [[ ${HOP_BIND_RUN[i]} == @menu ]]; then
      _hmt_out+=("$_B$key$_N opens this menu")
    else
      _hmt_out+=("$_B$key$_N: ${HOP_BIND_ABOUT[i]}")
    fi
  done
  _hmt_out+=(
    "$_B↑$_N / $_B↓$_N move the cursor, ${_B}enter$_N picks that shell"
    "press the first letter of a shell to pick it right away"
    "${_B}esc$_N keeps you in the current shell"
  )
}

hop::menu::run()
{
  local line name path i initial len key status choice seq
  local -a _names=() _paths=() _marks=() _is_current=() _hot=() _legend=() tips=() read_args=(-rsn1)
  local -A taken=()
  local _current _name_width=0 _inner=17 _rule='' _bar='' _selected=0 _menu_lines
  local _B _N _D _C _Y _X _BL _U _UC _UE

  _current=$(hop::model::shell_name "${1##*/}")
  while IFS=' ' read -r name path; do
    _names+=("$name")
    _paths+=("$path")
  done < <(hop::menu::list)
  ((${#_names[@]} >= 2)) || std::cli::die "fewer than two of the configured shells are installed"
  {
    exec 3<> /dev/tty
  } 2> /dev/null || std::cli::die "the menu needs a terminal"

  _hop_menu_colors
  for name in "${_names[@]}"; do
    ((${#name} > _name_width)) && _name_width=${#name}
  done
  for i in "${!_names[@]}"; do
    _marks[i]=
    _is_current[i]=0
    _hot[i]=0
    if [[ ${_names[i]} == "$_current" ]]; then
      _marks[i]=✓
      _is_current[i]=1
    fi
    ((i == 0)) && _marks[i]=${_marks[i]:+${_marks[i]} }•
    initial=${_names[i]:0:1}
    if [[ -z ${taken[${initial,,}]-} ]]; then
      taken[${initial,,}]=$i
      _hot[i]=1
    fi
    len=$((3 + _name_width))
    [[ -n ${_marks[i]} ]] && len=$((len + 2 + ${#_marks[i]}))
    ((len + 1 > _inner)) && _inner=$((len + 1))
  done
  for ((i = 0; i < _inner - 15; i++)); do _rule+=─; done
  for ((i = 0; i < _inner; i++)); do _bar+=─; done
  _menu_lines=$((${#_names[@]} + 4))
  _legend=("$_B$_U*$_UE$_N ${_D}key to select$_N")
  for i in "${!_names[@]}"; do
    ((_is_current[i])) && _legend+=("$_BL✓$_X ${_D}current$_N")
  done
  _legend+=("$_B$_Y•$_N$_X ${_D}default$_N")

  {
    if ((HOP_TIP)); then
      hop::menu::tips tips
      printf '\n%s[Tip]%s %s\n' "$_D" "$_N" "${tips[RANDOM % ${#tips[@]}]}"
    fi
    printf '\n'
    _hop_menu_render
  } >&3

  ((HOP_TIMEOUT > 0)) && read_args+=(-t "$HOP_TIMEOUT")
  choice=-1
  while :; do
    key=
    # read_args holds -r.
    # shellcheck disable=SC2162
    IFS= read "${read_args[@]}" key <&3
    status=$?
    if ((status > 128)); then
      choice=0
      break
    elif ((status != 0)); then
      _hop_menu_cancel
    fi
    case $key in
      '')
        choice=$_selected
        break
        ;;
      [[:alpha:]])
        key=${key,,}
        if [[ -n ${taken[$key]-} ]]; then
          choice=${taken[$key]}
          break
        fi
        ;;
      $'\e')
        seq=
        read -rsn2 -t 0.01 seq <&3 || true
        case $seq in
          '') _hop_menu_cancel ;;
          '[A' | 'OA') _selected=$(((_selected + ${#_names[@]} - 1) % ${#_names[@]})) ;;
          '[B' | 'OB') _selected=$(((_selected + 1) % ${#_names[@]})) ;;
          *) read -rsn8 -t 0.01 _ <&3 || true ;;
        esac
        printf '\e[%dA' "$_menu_lines" >&3
        _hop_menu_render >&3
        ;;
    esac
  done

  _hop_menu_clear
  name=${_names[choice]}
  if [[ $name == "$_current" ]]; then
    _hop_menu_notice "Staying in $name"
  elif [[ -n $_current ]]; then
    _hop_menu_notice "Switching from $_current to $name"
  else
    _hop_menu_notice "Switching to $name"
  fi
  printf '%s\n' "${_paths[choice]}"
}
