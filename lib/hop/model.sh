# SPDX-FileCopyrightText: 2026 Farhan Kurnia Pratama
#
# SPDX-License-Identifier: MIT OR Apache-2.0

# shellcheck shell=bash
# shellcheck disable=SC2034
[[ ${_HOP_MODEL_LOADED-} == 1 ]] && return 0
_HOP_MODEL_LOADED=1
std::core::import config cli

HOP_SHELL_NAMES='bash fish nushell zsh elvish xonsh pwsh tcsh'
HOP_SHELLS=()
HOP_DEFAULT=
HOP_TIMEOUT=0
HOP_TIP=1
HOP_BASH_START=0
HOP_CHECK_ON_START=1
HOP_GUIDE_FILE=
HOP_REQUIRED=()
HOP_OPTIONAL=()
# One entry per binding: its key, what it runs ("@menu" is the shell switch)
# and the label shown by `hop keys`.
HOP_BIND_KEY=()
HOP_BIND_RUN=()
HOP_BIND_ABOUT=()

std::config::define schema int 1
std::config::define core.color enum auto auto always never
std::config::define hop.menu.shells strarray "$HOP_SHELL_NAMES"
std::config::define hop.menu.default string ''
std::config::define hop.menu.timeout int 0
std::config::define hop.menu.tip bool true
std::config::define hop.menu.bash_start bool false
std::config::define hop.keys.menu string f5
std::config::define hop.keys.keys string f6
std::config::define hop.keys.help string f7
std::config::define 'hop.commands.*.key' string ''
std::config::define 'hop.commands.*.run' string ''
std::config::define 'hop.commands.*.about' string ''
std::config::define hop.check.required strarray 'mnn fzf lazygit hop'
std::config::define hop.check.optional strarray 'bash fish nu zsh elvish xonsh pwsh tcsh'
std::config::define 'hop.check.shells.*.required' strarray ''
std::config::define 'hop.check.shells.*.optional' strarray ''
std::config::define hop.check.on_start bool true
std::config::define 'hop.hints.*' string ''
std::config::define hop.guide.file string ''

hop::model::shell_name()
{
  case $1 in
    nu | nushell) printf nushell ;;
    *) printf '%s' "$1" ;;
  esac
}

hop::model::key_ok()
{
  [[ $1 =~ ^(f([1-9]|1[0-2])|alt\+[a-z])$ ]]
}

# F5, Alt+J
hop::model::key_label()
{
  local letter=${1#alt+}
  case $1 in
    f*) printf 'F%s' "${1#f}" ;;
    alt+*) printf 'Alt+%s' "${letter^^}" ;;
  esac
}

_hop_model_bind()
{
  local key=$1 run=$2 about=$3 i
  [[ -n $key ]] || return 0
  hop::model::key_ok "$key" || std::cli::config_die "invalid key '$key' for '$about': use f1 to f12 or alt+a to alt+z"
  for i in "${!HOP_BIND_KEY[@]}"; do
    [[ ${HOP_BIND_KEY[i]} != "$key" ]] || std::cli::config_die "key $key is bound twice: ${HOP_BIND_ABOUT[i]} and $about"
  done
  HOP_BIND_KEY+=("$key")
  HOP_BIND_RUN+=("$run")
  HOP_BIND_ABOUT+=("$about")
}

hop::model::load()
{
  local file=$1 value cpath name bkey run about
  local -a names=()
  std::config::load_file "$file" || true
  if [[ $STD_COLOR_MODE == auto ]] && std::config::has_file_value core.color; then
    std::config::get STD_COLOR_MODE core.color
  fi

  if [[ -n ${PICK_SHELL_CANDIDATES-} ]]; then
    read -r -a HOP_SHELLS <<< "$PICK_SHELL_CANDIDATES"
  else
    std::config::list_get HOP_SHELLS hop.menu.shells
  fi
  for value in "${!HOP_SHELLS[@]}"; do
    [[ ${HOP_SHELLS[value]} == nu ]] && HOP_SHELLS[value]=nushell
    [[ " $HOP_SHELL_NAMES " == *" ${HOP_SHELLS[value]} "* ]] \
      || std::cli::config_die "hop.menu.shells: unknown shell '${HOP_SHELLS[value]}' (known: $HOP_SHELL_NAMES)"
  done
  std::config::get HOP_DEFAULT hop.menu.default
  HOP_DEFAULT=${PICK_SHELL_DEFAULT:-$HOP_DEFAULT}
  [[ $HOP_DEFAULT == nu ]] && HOP_DEFAULT=nushell
  std::config::get HOP_TIMEOUT hop.menu.timeout
  HOP_TIMEOUT=${PICK_SHELL_TIMEOUT:-$HOP_TIMEOUT}
  [[ $HOP_TIMEOUT =~ ^[0-9]+$ ]] || std::cli::config_die "the menu timeout must be a whole number of seconds"
  std::config::get value hop.menu.tip
  HOP_TIP=1
  [[ $value == true && ${PICK_SHELL_TIP:-1} != 0 ]] || HOP_TIP=0
  std::config::get value hop.menu.bash_start
  [[ $value == true ]] && HOP_BASH_START=1
  std::config::get value hop.check.on_start
  [[ $value == true ]] || HOP_CHECK_ON_START=0
  std::config::get HOP_GUIDE_FILE hop.guide.file
  std::config::list_get HOP_REQUIRED hop.check.required
  std::config::list_get HOP_OPTIONAL hop.check.optional

  std::config::get bkey hop.keys.menu
  _hop_model_bind "$bkey" @menu "Switch shell"
  std::config::get bkey hop.keys.keys
  _hop_model_bind "$bkey" 'hop keys' "List key bindings"
  std::config::get bkey hop.keys.help
  _hop_model_bind "$bkey" 'hop help' "Show the shell guide"

  for cpath in "${!CFG_VAL[@]}"; do
    [[ $cpath =~ ^hop\.commands\.([^.]+)\.(key|run|about)$ ]] || continue
    [[ " ${names[*]} " == *" ${BASH_REMATCH[1]} "* ]] || names+=("${BASH_REMATCH[1]}")
  done
  if ((${#names[@]} == 0)); then
    _hop_model_bind f9 mnn "Run mnn"
    _hop_model_bind f10 fzf "Run fzf"
    _hop_model_bind f11 lazygit "Run lazygit"
    _hop_model_bind f12 tmux "Run tmux"
    return 0
  fi
  # Listed in key order: F1 to F12, then Alt with a letter.
  while IFS=' ' read -r _ name; do
    std::config::get bkey "hop.commands.$name.key"
    std::config::get run "hop.commands.$name.run"
    std::config::get about "hop.commands.$name.about"
    [[ -n $run ]] || run=$name
    [[ $run != *$'\n'* ]] || std::cli::config_die "hop.commands.$name.run must be one line"
    _hop_model_bind "$bkey" "$run" "${about:-Run $run}"
  done < <(for name in "${names[@]}"; do
    std::config::get bkey "hop.commands.$name.key"
    case $bkey in
      f*) printf '%03d %s\n' "${bkey#f}" "$name" ;;
      *) printf '1%s %s\n' "$bkey" "$name" ;;
    esac
  done | LC_ALL=C sort)
}

# hop::model::hint NAME: the hint configured for a program, if any.
hop::model::hint()
{
  local -n _hmh_out=$1
  _hmh_out=
  [[ -n ${CFG_VAL["hop.hints.$2"]+x} ]] && _hmh_out=${CFG_VAL["hop.hints.$2"]}
  return 0
}
