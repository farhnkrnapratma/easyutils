# SPDX-FileCopyrightText: 2026 Farhan Kurnia Pratama
#
# SPDX-License-Identifier: MIT OR Apache-2.0

# shellcheck shell=bash
# shellcheck disable=SC2034,SC2016
[[ ${_HOP_INIT_LOADED-} == 1 ]] && return 0
_HOP_INIT_LOADED=1
std::core::import cli hop/model

# What a binding types: the shell switch is the switch-shell command that
# every integration defines.
_hop_init_cmd()
{
  if [[ $1 == @menu ]]; then printf switch-shell; else printf '%s' "$1"; fi
}

# The escape sequence a key sends, in readline/zle notation.
_hop_init_seq()
{
  case $1 in
    f1) printf '\\eOP' ;;
    f2) printf '\\eOQ' ;;
    f3) printf '\\eOR' ;;
    f4) printf '\\eOS' ;;
    f5) printf '\\e[15~' ;;
    f6) printf '\\e[17~' ;;
    f7) printf '\\e[18~' ;;
    f8) printf '\\e[19~' ;;
    f9) printf '\\e[20~' ;;
    f10) printf '\\e[21~' ;;
    f11) printf '\\e[23~' ;;
    f12) printf '\\e[24~' ;;
    alt+*) printf '\\e%s' "${1#alt+}" ;;
  esac
}

# Single quotes for sh-like shells (bash, zsh).
_hop_sq()
{
  printf "'%s'" "${1//\'/\'\\\'\'}"
}

# Single quotes for fish, xonsh (Python) and nushell raw strings.
_hop_fq()
{
  local s=${1//\\/\\\\}
  printf "'%s'" "${s//\'/\\\'}"
}

# Single quotes for elvish and PowerShell, where '' is a quote.
_hop_dq()
{
  printf "'%s'" "${1//\'/\'\'}"
}

_hop_init_bash()
{
  local i seq arg map
  cat << 'EOF'
switch-shell()
{
  local c n
  c=$(command hop --current bash) || return 0
  n=${c##*/}
  [[ -n $c && $n != bash ]] || return 0
  export HOP_SKIP=1
  [[ $n == pwsh ]] && exec "$c" -NoLogo
  exec "$c"
}
EOF
  for i in "${!HOP_BIND_KEY[@]}"; do
    seq=$(_hop_init_seq "${HOP_BIND_KEY[i]}")
    arg="\"$seq\": $(_hop_init_cmd "${HOP_BIND_RUN[i]}")"
    for map in emacs vi-insert vi-command; do
      printf 'bind -m %s -x %s\n' "$map" "$(_hop_sq "$arg")"
    done
  done
  if ((HOP_BASH_START)); then
    cat << 'EOF'
if [[ -z ${_HOP_STARTED-} ]]; then
  _HOP_STARTED=1
  if [[ -z ${HOP_SKIP-} && ${SHELL_PICKER_DISABLE:-0} == 0 && -z ${BASH_EXECUTION_STRING-} && -t 0 && -t 1 ]]; then
    _hop_parent=
    { read -r _hop_parent < "/proc/$PPID/comm"; } 2> /dev/null || _hop_parent=$(ps -o comm= -p "$PPID" 2> /dev/null)
    case ${_hop_parent##*/} in
      bash | sh | zsh | fish | nu | elvish | xonsh | pwsh | tcsh | csh) ;;
      *) switch-shell ;;
    esac
    unset _hop_parent
  fi
fi
EOF
  fi
  printf 'unset HOP_SKIP\n'
  ((HOP_CHECK_ON_START)) && printf 'command hop check bash\n'
  return 0
}

_hop_init_zsh()
{
  local i seq map
  cat << 'EOF'
switch-shell()
{
  local c n
  c=$(command hop --current zsh) || return 0
  n=${c:t}
  [[ -n $c && $n != zsh ]] || return 0
  export HOP_SKIP=1
  [[ $n == pwsh ]] && exec "$c" -NoLogo
  exec "$c"
}
EOF
  for i in "${!HOP_BIND_KEY[@]}"; do
    seq=$(_hop_init_seq "${HOP_BIND_KEY[i]}")
    printf '_hop_bind_%d() { BUFFER=%s; zle accept-line; }\n' "$i" "$(_hop_sq " $(_hop_init_cmd "${HOP_BIND_RUN[i]}")")"
    printf 'zle -N _hop_bind_%d\n' "$i"
    for map in emacs viins vicmd; do
      printf 'bindkey -M %s %s _hop_bind_%d\n' "$map" "$(_hop_sq "$seq")" "$i"
    done
  done
  printf 'unset HOP_SKIP\n'
  ((HOP_CHECK_ON_START)) && printf 'command hop check zsh\n'
  return 0
}

_hop_init_fish()
{
  local i key new old body mode
  cat << 'EOF'
function switch-shell --description 'Pick another shell and switch to it'
    set -l c (command hop --current fish); or return 0
    test -n "$c"; or return 0
    set -l n (string replace -r '.*/' '' -- $c)
    test "$n" = fish; and return 0
    set -gx HOP_SKIP 1
    if test "$n" = pwsh
        exec $c -NoLogo
    end
    exec $c
end
set -l _hop_old (string match -qr '^[0-3]\.' -- $version; and echo 1)
EOF
  for i in "${!HOP_BIND_KEY[@]}"; do
    key=${HOP_BIND_KEY[i]}
    body=$(_hop_fq "commandline -r -- $(_hop_fq "$(_hop_init_cmd "${HOP_BIND_RUN[i]}")"); commandline -f execute")
    case $key in
      f*) new=$key old="-k $key" ;;
      alt+*) new=alt-${key#alt+} old="\\e${key#alt+}" ;;
    esac
    for mode in default insert; do
      printf 'if test -n "$_hop_old"; bind -M %s %s %s; else; bind -M %s %s %s; end\n' "$mode" "$old" "$body" "$mode" "$new" "$body"
    done
  done
  printf 'set -e HOP_SKIP\n'
  ((HOP_CHECK_ON_START)) && printf 'command hop check fish\n'
  return 0
}

_hop_init_nushell()
{
  local i key mod code cmd
  cat << 'EOF'
def switch-shell [] {
    let r = (^hop --current nushell | complete)
    if $r.exit_code != 0 { return }
    let c = ($r.stdout | str trim)
    if ($c | is-empty) { return }
    let n = ($c | path basename)
    if $n == "nu" { return }
    $env.HOP_SKIP = "1"
    if $n == "pwsh" { exec $c -NoLogo } else { exec $c }
}
EOF
  printf '$env.config = ($env.config? | default {})\n$env.config.keybindings = ($env.config.keybindings? | default [] | append [\n'
  for i in "${!HOP_BIND_KEY[@]}"; do
    key=${HOP_BIND_KEY[i]}
    case $key in
      f*) mod=none code=$key ;;
      alt+*) mod=alt code=char_${key#alt+} ;;
    esac
    cmd=$(_hop_init_cmd "${HOP_BIND_RUN[i]}")
    cmd=${cmd//\\/\\\\}
    printf '    { name: hop_%s, modifier: %s, keycode: %s, mode: [emacs, vi_insert, vi_normal], event: { send: executehostcommand, cmd: "%s" } }\n' \
      "${key/+/_}" "$mod" "$code" "${cmd//\"/\\\"}"
  done
  printf '])\n'
  printf 'hide-env --ignore-errors HOP_SKIP\n'
  ((HOP_CHECK_ON_START)) && printf '^hop check nushell\n'
  return 0
}

_hop_init_elvish()
{
  local i key name
  cat << 'EOF'
use str
use path
fn switch-shell {
  var c = ''
  try {
    set c = (str:trim-space (e:hop --current elvish | slurp))
  } catch {
    return
  }
  if (eq $c '') {
    return
  }
  var n = (path:base $c)
  if (has-value ['' elvish] $n) {
    return
  }
  set-env HOP_SKIP 1
  # Elvish's exec does not reliably replace it, so run the shell and leave with it.
  if (eq $n pwsh) {
    $c -NoLogo
  } else {
    $c
  }
  exit
}
edit:add-var switch-shell~ $switch-shell~
EOF
  for i in "${!HOP_BIND_KEY[@]}"; do
    key=${HOP_BIND_KEY[i]}
    case $key in
      f*) name=F${key#f} ;;
      alt+*) name=Alt-${key#alt+} ;;
    esac
    printf 'set edit:insert:binding[%s] = { set edit:current-command = %s; edit:return-line }\n' \
      "$name" "$(_hop_dq "$(_hop_init_cmd "${HOP_BIND_RUN[i]}")")"
  done
  printf 'unset-env HOP_SKIP\n'
  ((HOP_CHECK_ON_START)) && printf 'e:hop check elvish\n'
  return 0
}

_hop_init_xonsh()
{
  local i key
  cat << 'EOF'
def _hop_switch_shell(args=None):
    import os
    import subprocess
    r = subprocess.run(['hop', '--current', 'xonsh'], stdout=subprocess.PIPE, text=True, env=${...}.detype())
    c = r.stdout.strip()
    n = os.path.basename(c)
    if r.returncode != 0 or n in ('', 'xonsh'):
        return
    if __xonsh__.history is not None:
        __xonsh__.history.flush(at_exit=True)
    env = ${...}.detype()
    env['HOP_SKIP'] = '1'
    os.execve(c, [c, '-NoLogo'] if n == 'pwsh' else [c], env)


aliases['switch-shell'] = _hop_switch_shell


@events.on_ptk_create
def _hop_bind(prompter, history, completer, bindings, **kw):
    def run(command):
        def handler(event):
            event.current_buffer.text = command
            event.current_buffer.validate_and_handle()
        return handler
    for keys, command in [
EOF
  for i in "${!HOP_BIND_KEY[@]}"; do
    key=${HOP_BIND_KEY[i]}
    case $key in
      f*) printf "        (('%s',), %s),\n" "$key" "$(_hop_fq "$(_hop_init_cmd "${HOP_BIND_RUN[i]}")")" ;;
      alt+*) printf "        (('escape', '%s'), %s),\n" "${key#alt+}" "$(_hop_fq "$(_hop_init_cmd "${HOP_BIND_RUN[i]}")")" ;;
    esac
  done
  cat << 'EOF'
    ]:
        bindings.add(*keys)(run(command))


${...}.pop('HOP_SKIP', None)
EOF
  ((HOP_CHECK_ON_START)) && printf '![hop check xonsh]\n'
  return 0
}

_hop_init_pwsh()
{
  local i key chord
  cat << 'EOF'
function switch-shell {
    $c = "$(hop --current pwsh)".Trim()
    if ($LASTEXITCODE -ne 0 -or -not $c) { return }
    $n = Split-Path -Leaf $c
    if ($n -eq 'pwsh') { return }
    # PowerShell cannot replace itself: run the shell and leave with it.
    $env:HOP_SKIP = '1'
    & $c
    exit $LASTEXITCODE
}
function _hop_bind([string]$Chord, [string]$Command) {
    $handler = {
        [Microsoft.PowerShell.PSConsoleReadLine]::RevertLine()
        [Microsoft.PowerShell.PSConsoleReadLine]::Insert($Command)
        [Microsoft.PowerShell.PSConsoleReadLine]::AcceptLine()
    }.GetNewClosure()
    if ((Get-PSReadLineOption).EditMode -eq 'Vi') {
        foreach ($mode in 'Insert', 'Command') {
            Set-PSReadLineKeyHandler -ViMode $mode -Chord $Chord -ScriptBlock $handler
        }
    } else {
        Set-PSReadLineKeyHandler -Chord $Chord -ScriptBlock $handler
    }
}
EOF
  for i in "${!HOP_BIND_KEY[@]}"; do
    key=${HOP_BIND_KEY[i]}
    case $key in
      f*) chord=F${key#f} ;;
      alt+*) chord=Alt+${key#alt+} ;;
    esac
    printf '_hop_bind %s %s\n' "$chord" "$(_hop_dq "$(_hop_init_cmd "${HOP_BIND_RUN[i]}")")"
  done
  printf 'Remove-Item Function:_hop_bind\nRemove-Item Env:HOP_SKIP -ErrorAction Ignore\n'
  ((HOP_CHECK_ON_START)) && printf '& hop check pwsh\n'
  return 0
}

# tcsh runs this through eval "`hop init tcsh`", which joins the lines, so
# every statement ends with a semicolon.
_hop_init_tcsh()
{
  local i seq cmd
  printf "alias switch-shell 'eval \"\`hop switch tcsh\`\"';\n"
  for i in "${!HOP_BIND_KEY[@]}"; do
    seq=$(_hop_init_seq "${HOP_BIND_KEY[i]}")
    cmd=$(_hop_init_cmd "${HOP_BIND_RUN[i]}")
    cmd=${cmd//\\/\\\\}
    cmd=${cmd//^/\\^}
    cmd=${cmd//!/\\!}
    printf "bindkey -s '%s' '^A^K%s\\\\n';\n" "${seq//\\e/^[}" "${cmd//\'/\'\\\'\'}"
  done
  printf 'unsetenv HOP_SKIP;\n'
  ((HOP_CHECK_ON_START)) && printf 'hop check tcsh;\n'
  return 0
}

hop::init::print()
{
  local shell
  shell=$(hop::model::shell_name "$1")
  [[ " $HOP_SHELL_NAMES " == *" $shell "* ]] || std::cli::usage_die "unknown shell: $1 (known: $HOP_SHELL_NAMES)"
  "_hop_init_$shell"
}

# hop::init::switch SHELL: run the menu and print the line that replaces the
# shell with the chosen one; tcsh evaluates it, since an alias cannot branch.
hop::init::switch()
{
  local shell path name
  shell=$(hop::model::shell_name "$1")
  [[ $shell == tcsh ]] || std::cli::usage_die "switch supports only tcsh; the other shells use switch-shell from hop init"
  path=$(hop::menu::run tcsh) || return 1
  name=${path##*/}
  [[ -n $path && $name != tcsh ]] || return 0
  [[ $path != *[\'!\\]* ]] || std::cli::die "cannot hand this path to tcsh: $path"
  if [[ $name == pwsh ]]; then
    printf "setenv HOP_SKIP 1; exec '%s' -NoLogo\n" "$path"
  else
    printf "setenv HOP_SKIP 1; exec '%s'\n" "$path"
  fi
}
