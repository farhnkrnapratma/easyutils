# SPDX-FileCopyrightText: 2026 Farhan Kurnia Pratama
#
# SPDX-License-Identifier: MIT OR Apache-2.0

# shellcheck shell=bash
# shellcheck disable=SC2034
[[ ${_HOP_GUIDE_LOADED-} == 1 ]] && return 0
_HOP_GUIDE_LOADED=1
std::core::import cli fs hop/model

HOP_SECTIONS='keys menu programs guide'

_hop_guide_colors()
{
  local fd=$1
  if [[ $STD_COLOR_MODE == always || ($STD_COLOR_MODE == auto && -z ${NO_COLOR-} && -t $fd) ]]; then
    _B=$'\e[1m' _N=$'\e[22m' _D=$'\e[2m' _R=$'\e[31m' _G=$'\e[32m' _Y=$'\e[33m' _Z=$'\e[39m'
  else
    _B='' _N='' _D='' _R='' _G='' _Y='' _Z=''
  fi
}

# hop::guide::found ENTRY: an entry is a command, a path (~ allowed) or
# alternatives separated by |; it is found when any alternative is.
hop::guide::found()
{
  local alt
  local -a alts=()
  IFS='|' read -r -a alts <<< "$1"
  for alt in "${alts[@]}"; do
    case $alt in
      '~'/*) [[ -e $HOME/${alt#\~/} ]] && return 0 ;;
      */*) [[ -e $alt ]] && return 0 ;;
      *) command -v -- "$alt" > /dev/null 2>&1 && return 0 ;;
    esac
  done
  return 1
}

hop::guide::label()
{
  local first=${1%%|*}
  printf '%s' "${first##*/}"
}

_hop_guide_lists()
{
  local shell=$1
  local -a extra=()
  _req=("${HOP_REQUIRED[@]}")
  _opt=("${HOP_OPTIONAL[@]}")
  [[ -n $shell ]] || return 0
  std::config::list_get extra "hop.check.shells.$shell.required"
  _req+=("${extra[@]}")
  std::config::list_get extra "hop.check.shells.$shell.optional"
  _opt+=("${extra[@]}")
}

hop::guide::check()
{
  local shell entry hint label
  local -a _req=() _opt=()
  local _B _N _D _R _G _Y _Z
  [[ ${HOP_QUIET:-0} == 0 && ${BASHRC_QUIET:-0} == 0 ]] || return 0
  shell=$1
  [[ $shell == nu ]] && shell=nushell
  if [[ -n $shell && " $HOP_SHELL_NAMES " != *" $shell "* ]]; then
    std::cli::usage_die "unknown shell: $1 (known: $HOP_SHELL_NAMES)"
  fi
  _hop_guide_colors 2
  _hop_guide_lists "$shell"
  for entry in "${_req[@]}"; do
    hop::guide::found "$entry" && continue
    label=$(hop::guide::label "$entry")
    hop::model::hint hint "$label"
    printf '%s[%s]%s %s is not installed%s\n' "$_R" "${shell:-hop}" "$_Z" "$label" "${hint:+ ($hint)}" >&2
  done
  for entry in "${_opt[@]}"; do
    hop::guide::found "$entry" && continue
    label=$(hop::guide::label "$entry")
    hop::model::hint hint "$label"
    printf '%s[%s]%s %s is not installed%s\n' "$_Y" "${shell:-hop}" "$_Z" "$label" "${hint:+ ($hint)}" >&2
  done
  return 0
}

hop::guide::keys_box()
{
  local i key_width=0 desc_width=0 inner rule='' bar='' key
  local -a keys=()
  for i in "${!HOP_BIND_KEY[@]}"; do
    keys[i]=$(hop::model::key_label "${HOP_BIND_KEY[i]}")
    ((${#keys[i]} > key_width)) && key_width=${#keys[i]}
    ((${#HOP_BIND_ABOUT[i]} > desc_width)) && desc_width=${#HOP_BIND_ABOUT[i]}
  done
  inner=$((2 + key_width + 3 + desc_width + 2))
  ((inner < 14)) && inner=14
  for ((i = 0; i < inner - 11; i++)); do rule+=─; done
  for ((i = 0; i < inner; i++)); do bar+=─; done
  printf '╭─ %sKeybinds%s %s╮\n' "$_B" "$_N" "$rule"
  if ((${#keys[@]} == 0)); then
    printf '│  %-*s│\n' "$((inner - 2))" 'none'
  fi
  for i in "${!keys[@]}"; do
    printf '│  %s%-*s%s   %s%-*s%s  │\n' "$_B" "$key_width" "${keys[i]}" "$_N" "$_D" "$desc_width" "${HOP_BIND_ABOUT[i]}" "$_N"
  done
  printf '╰%s╯\n' "$bar"
}

hop::guide::keys()
{
  local _B _N _D _R _G _Y _Z key seq lines
  # Only an interactive call waits for a key; captured output gets the box.
  if [[ ! -t 1 ]] || ! {
    exec 3<> /dev/tty
  } 2> /dev/null; then
    _hop_guide_colors 1
    hop::guide::keys_box
    return 0
  fi
  _hop_guide_colors 3
  {
    hop::guide::keys_box
    printf '  %sq%s %s/%s %sesc%s  %sClose%s\n' "$_B" "$_N" "$_D" "$_N" "$_B" "$_N" "$_D" "$_N"
  } >&3
  lines=$((${#HOP_BIND_KEY[@]} + 3))
  ((${#HOP_BIND_KEY[@]} == 0)) && lines=4
  while :; do
    key=
    IFS= read -rsn1 key <&3 || break
    case $key in
      q | Q) break ;;
      $'\e')
        seq=
        read -rsn2 -t 0.01 seq <&3 || true
        [[ -z $seq ]] && break
        read -rsn8 -t 0.01 _ <&3 || true
        ;;
    esac
  done
  printf '\e[%dA\e[J' "$lines" >&3
}

_hop_guide_heading()
{
  printf '\n%s%s%s\n\n' "$_B" "$1" "$_N"
}

_hop_guide_section_keys()
{
  local i
  _hop_guide_heading "Key bindings"
  for i in "${!HOP_BIND_KEY[@]}"; do
    printf '  %s%-7s%s %s\n' "$_B" "$(hop::model::key_label "${HOP_BIND_KEY[i]}")" "$_N" "${HOP_BIND_ABOUT[i]}"
  done
  ((${#HOP_BIND_KEY[@]})) || printf '  none\n'
  cat << EOF

  The keys come from [hop.keys] and [hop.commands] in hop.toml and work in
  every shell that loads ${_B}hop init${_N}, in emacs and vi modes.
  ${_B}switch-shell${_N} opens the shell menu from any of those shells.
EOF
}

_hop_guide_section_menu()
{
  _hop_guide_heading "Shell menu"
  cat << EOF
  ${_B}↑${_N} ${_D}/${_N} ${_B}↓${_N}   Move the ${_B}▸${_N} cursor (wraps around)
  ${_B}a-z${_N}     Pick the shell whose underlined letter you press
  ${_B}enter${_N}   Pick the shell under the cursor (starts on the default)
  ${_B}esc${_N}     Cancel and stay in the current shell

  Shells offered: ${HOP_SHELLS[*]}; the default (${HOP_DEFAULT:-the first}) is listed
  first, then the others A-Z. Set them in [hop.menu].
EOF
}

_hop_guide_status()
{
  local color=$1 entry mark label hint
  shift
  for entry; do
    label=$(hop::guide::label "$entry")
    hop::model::hint hint "$label"
    mark="$color✗$_Z"
    hop::guide::found "$entry" && mark="$_G✓$_Z"
    printf '  %s %-24s %s%s%s\n' "$mark" "$label" "$_D" "$hint" "$_N"
  done
}

_hop_guide_section_programs()
{
  local -a _req=() _opt=()
  _hop_guide_lists ''
  _hop_guide_heading "Programs"
  printf '  %sRequired%s\n' "$_B" "$_N"
  _hop_guide_status "$_R" "${_req[@]}"
  printf '\n  %sOptional%s\n' "$_B" "$_N"
  _hop_guide_status "$_Y" "${_opt[@]}"
}

_hop_guide_section_guide()
{
  local file=$HOP_GUIDE_FILE line
  [[ -n $file ]] || return 0
  case $file in
    '~'/*) file=$HOME/${file#\~/} ;;
    /*) ;;
    *) file=${HOP_CONFIG%/*}/$file ;;
  esac
  if [[ ! -f $file || ! -r $file ]]; then
    printf '\n  %sguide file not found: %s%s\n' "$_D" "$file" "$_N"
    return 0
  fi
  while IFS= read -r line || [[ -n $line ]]; do
    [[ ${line//$'\t'/} == *[[:cntrl:]]* ]] && std::term::safe line "$line"
    if [[ $line == '# '* ]]; then
      _hop_guide_heading "${line#\# }"
    else
      printf '%s\n' "$line"
    fi
  done < "$file"
}

hop::guide::help()
{
  local section=$1 s
  local -a sections=()
  local _B _N _D _R _G _Y _Z
  if [[ -n $section ]]; then
    [[ " $HOP_SECTIONS " == *" $section "* ]] || std::cli::usage_die "unknown section: $section (one of: $HOP_SECTIONS)"
    sections=("$section")
  else
    read -r -a sections <<< "$HOP_SECTIONS"
  fi
  _hop_guide_colors 1
  {
    printf '%sSHELL GUIDE%s  %sQ closes, / searches%s\n' "$_B" "$_N" "$_D" "$_N"
    for s in "${sections[@]}"; do
      "_hop_guide_section_$s"
    done
    printf '\n'
  } | if [[ -t 1 ]] && command -v less > /dev/null 2>&1; then
    less -R
  else
    cat
  fi
}
