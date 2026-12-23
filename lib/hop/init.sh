# SPDX-FileCopyrightText: 2026 Farhan Kurnia Pratama
#
# SPDX-License-Identifier: MIT OR Apache-2.0

# shellcheck shell=bash
# shellcheck disable=SC2034,SC2016
[[ ${_HOP_INIT_LOADED-} == 1 ]] && return 0
_HOP_INIT_LOADED=1
std::core::import cli hop/model hop/guide

# What a binding types: the shell switch is the switch-shell command that
# every integration defines.
_hop_init_cmd()
{
  if [[ $2 == @menu ]]; then printf -v "$1" switch-shell; else printf -v "$1" '%s' "$2"; fi
}

# The escape sequence a key sends, in readline/zle notation.
_hop_init_seq()
{
  local -n _his_out=$1
  case $2 in
    f1) _his_out='\eOP' ;;
    f2) _his_out='\eOQ' ;;
    f3) _his_out='\eOR' ;;
    f4) _his_out='\eOS' ;;
    f5) _his_out='\e[15~' ;;
    f6) _his_out='\e[17~' ;;
    f7) _his_out='\e[18~' ;;
    f8) _his_out='\e[19~' ;;
    f9) _his_out='\e[20~' ;;
    f10) _his_out='\e[21~' ;;
    f11) _his_out='\e[23~' ;;
    f12) _his_out='\e[24~' ;;
    alt+*) _his_out="\\e${2#alt+}" ;;
  esac
}

# Single quotes for sh-like shells (bash, zsh).
_hop_sq()
{
  printf -v "$1" "'%s'" "${2//\'/\'\\\'\'}"
}

# Single quotes for fish, xonsh (Python) and nushell raw strings.
_hop_fq()
{
  local s=${2//\\/\\\\}
  printf -v "$1" "'%s'" "${s//\'/\\\'}"
}

# Single quotes for elvish and PowerShell, where '' is a quote.
_hop_dq()
{
  printf -v "$1" "'%s'" "${2//\'/\'\'}"
}

_hop_init_bash()
{
  local i seq cmd arg q map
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
    _hop_init_seq seq "${HOP_BIND_KEY[i]}"
    _hop_init_cmd cmd "${HOP_BIND_RUN[i]}"
    arg="\"$seq\": $cmd"
    _hop_sq q "$arg"
    for map in emacs vi-insert vi-command; do
      printf 'bind -m %s -x %s\n' "$map" "$q"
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
  return 0
}

_hop_init_zsh()
{
  local i seq cmd q qseq map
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
    _hop_init_seq seq "${HOP_BIND_KEY[i]}"
    _hop_init_cmd cmd "${HOP_BIND_RUN[i]}"
    _hop_sq q " $cmd"
    _hop_sq qseq "$seq"
    printf '_hop_bind_%d() { BUFFER=%s; zle accept-line; }\n' "$i" "$q"
    printf 'zle -N _hop_bind_%d\n' "$i"
    for map in emacs viins vicmd; do
      printf 'bindkey -M %s %s _hop_bind_%d\n' "$map" "$qseq" "$i"
    done
  done
  printf 'unset HOP_SKIP\n'
  return 0
}

_hop_init_fish()
{
  local i key new old cmd q body mode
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
    _hop_init_cmd cmd "${HOP_BIND_RUN[i]}"
    _hop_fq q "$cmd"
    _hop_fq body "commandline -r -- $q; commandline -f execute"
    case $key in
      f*) new=$key old="-k $key" ;;
      alt+*) new=alt-${key#alt+} old="\\e${key#alt+}" ;;
    esac
    for mode in default insert; do
      printf 'if test -n "$_hop_old"; bind -M %s %s %s; else; bind -M %s %s %s; end\n' "$mode" "$old" "$body" "$mode" "$new" "$body"
    done
  done
  printf 'set -e HOP_SKIP\n'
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
    _hop_init_cmd cmd "${HOP_BIND_RUN[i]}"
    cmd=${cmd//\\/\\\\}
    printf '    { name: hop_%s, modifier: %s, keycode: %s, mode: [emacs, vi_insert, vi_normal], event: { send: executehostcommand, cmd: "%s" } }\n' \
      "${key/+/_}" "$mod" "$code" "${cmd//\"/\\\"}"
  done
  printf '])\n'
  printf 'hide-env --ignore-errors HOP_SKIP\n'
  return 0
}

_hop_init_elvish()
{
  local i key name cmd q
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
    _hop_init_cmd cmd "${HOP_BIND_RUN[i]}"
    _hop_dq q "$cmd"
    printf 'set edit:insert:binding[%s] = { set edit:current-command = %s; edit:return-line }\n' "$name" "$q"
  done
  printf 'unset-env HOP_SKIP\n'
  return 0
}

_hop_init_xonsh()
{
  local i key cmd q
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
    _hop_init_cmd cmd "${HOP_BIND_RUN[i]}"
    _hop_fq q "$cmd"
    case $key in
      f*) printf "        (('%s',), %s),\n" "$key" "$q" ;;
      alt+*) printf "        (('escape', '%s'), %s),\n" "${key#alt+}" "$q" ;;
    esac
  done
  cat << 'EOF'
    ]:
        bindings.add(*keys)(run(command))


${...}.pop('HOP_SKIP', None)
EOF
  return 0
}

_hop_init_pwsh()
{
  local i key chord cmd q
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
    _hop_init_cmd cmd "${HOP_BIND_RUN[i]}"
    _hop_dq q "$cmd"
    printf '_hop_bind %s %s\n' "$chord" "$q"
  done
  printf 'Remove-Item Function:_hop_bind\nRemove-Item Env:HOP_SKIP -ErrorAction Ignore\n'
  return 0
}

# tcsh runs this through eval "`hop init tcsh`", which joins the lines, so
# every statement ends with a semicolon.
_hop_init_tcsh()
{
  local i seq cmd
  printf "alias switch-shell 'eval \"\`hop switch tcsh\`\"';\n"
  for i in "${!HOP_BIND_KEY[@]}"; do
    _hop_init_seq seq "${HOP_BIND_KEY[i]}"
    _hop_init_cmd cmd "${HOP_BIND_RUN[i]}"
    cmd=${cmd//\\/\\\\}
    cmd=${cmd//^/\\^}
    cmd=${cmd//!/\\!}
    printf "bindkey -s '%s' '^A^K%s\\\\n';\n" "${seq//\\e/^[}" "${cmd//\'/\'\\\'\'}"
  done
  printf 'unsetenv HOP_SKIP;\n'
  return 0
}

hop::init::print()
{
  local shell=$1
  [[ $shell == nu ]] && shell=nushell
  [[ " $HOP_SHELL_NAMES " == *" $shell "* ]] || std::cli::usage_die "unknown shell: $1 (known: $HOP_SHELL_NAMES)"
  "_hop_init_$shell"
  # The startup check runs here rather than in a second hop process; nushell
  # saves this output to a file, so it keeps the line.
  ((HOP_CHECK_ON_START)) || return 0
  if [[ $shell == nushell ]]; then
    printf '^hop check nushell\n'
  else
    hop::guide::check "$shell"
  fi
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
