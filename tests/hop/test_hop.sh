#!/usr/bin/env bash
# shellcheck disable=SC2016
set -uo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)
# shellcheck source=../lib/assert.sh
source -- "$ROOT/tests/lib/assert.sh"
HOP=$ROOT/bin/hop

WORK=$(mktemp -d "${TMPDIR:-/tmp}/hop.XXXXXX")
trap 'rm -rf -- "$WORK"' EXIT
export HOME=$WORK/home XDG_CONFIG_HOME=$WORK/cfg XDG_STATE_HOME=$WORK/state
unset PICK_SHELL_CANDIDATES PICK_SHELL_DEFAULT PICK_SHELL_TIMEOUT PICK_SHELL_TIP HOP_QUIET BASHRC_QUIET NO_COLOR
mkdir -p -- "$HOME" "$XDG_CONFIG_HOME/easyutils" "$WORK/bin"
CFG=$XDG_CONFIG_HOME/easyutils/hop.toml
ln -s -- "$HOP" "$WORK/bin/hop"
export PATH=$WORK/bin:$PATH

hop()
{
  bash "$HOP" "$@" < /dev/null
}

out=$(hop -V)
assert_eq "hop (easyutils) $EU_VERSION" "$out" "-V prints the suite version"
hop --help > /dev/null
assert_eq 0 "$?" "--help succeeds"
hop --disable-log -V > /dev/null 2>&1
assert_eq 0 "$?" "--disable-log is accepted as an alias of --no-log"
hop bogus > /dev/null 2>&1
assert_eq 2 "$?" "an unknown command is a usage error"
hop init > /dev/null 2>&1
assert_eq 2 "$?" "init without a shell is a usage error"
hop init ksh > /dev/null 2>&1
assert_eq 2 "$?" "init with an unknown shell is a usage error"
hop switch bash > /dev/null 2>&1
assert_eq 2 "$?" "switch is only for tcsh"

# Without a terminal, `hop keys` prints the box on stdout.
out=$(hop keys)
for want in "F5    Switch shell" "F6    List key bindings" "F7    Show the shell guide" "F9    Run mnn" "F10   Run fzf" "F11   Run lazygit" "F12   Run tmux"; do
  assert_contains "$want" "$out" "default binding: $want"
done

cat > "$CFG" << 'EOF'
[hop.keys]
help = ""
[hop.commands.lg]
key = "alt+g"
run = "lazygit --use-config-dir ~/x"
about = "Git"
EOF
out=$(hop keys)
assert_contains "Alt+G   Git" "$out" "a custom command is bound"
assert_false "own commands replace the defaults" grep -q 'Run mnn' <<< "$out"
assert_false "an empty key turns a binding off" grep -q 'shell guide' <<< "$out"

printf '[hop.keys]\nmenu = "ctrl+x"\n' > "$CFG"
hop keys > /dev/null 2>&1
assert_eq 78 "$?" "an invalid key is a configuration error"
printf '[hop.keys]\nmenu = "f9"\n' > "$CFG"
out=$(hop keys 2>&1)
assert_eq 78 "$?" "a key bound twice is a configuration error"
assert_contains "bound twice" "$out" "the duplicate is named"
printf '[hop.menu]\nshells = ["bash", "ksh"]\n' > "$CFG"
hop keys > /dev/null 2>&1
assert_eq 78 "$?" "an unknown shell is a configuration error"
printf '[hop.nope]\nx = 1\n' > "$CFG"
hop keys > /dev/null 2>&1
assert_eq 78 "$?" "an unknown setting is a configuration error"

# --gen-config writes the defaults, and they load back unchanged.
rm -f -- "$CFG"
hop --gen-config > /dev/null 2>&1
assert_true "--gen-config writes the file" test -f "$CFG"
assert_eq 600 "$(stat -c %a -- "$CFG" 2> /dev/null || stat -f %Lp -- "$CFG")" "the config is private"
gen=$(hop keys)
rm -f -- "$CFG"
assert_eq "$(hop keys)" "$gen" "the generated config matches the built-in defaults"
hop --gen-config > /dev/null 2>&1
hop --gen-config > /dev/null 2>&1
assert_eq 1 "$?" "--gen-config never overwrites"
rm -f -- "$CFG"

# check: commands, ~ paths and alternatives; hints; quiet switches.
mkdir -p -- "$HOME/.local/share/blesh"
touch -- "$HOME/.local/share/blesh/ble.sh"
cat > "$CFG" << 'EOF'
[hop.check]
required = ["sh", "hop-missing-tool", "nope-a|sh"]
optional = ["hop-missing-optional"]
[hop.check.shells.bash]
required = ["~/.local/share/blesh/ble.sh", "~/.missing/thing.sh"]
[hop.hints]
hop-missing-tool = "install it from example.org"
EOF
out=$(hop check bash 2>&1 > /dev/null)
assert_contains "[bash] hop-missing-tool is not installed (install it from example.org)" "$out" "a missing program is reported with its hint"
assert_contains "[bash] hop-missing-optional is not installed" "$out" "a missing optional program is reported"
assert_contains "[bash] thing.sh is not installed" "$out" "a missing path is reported by its name"
assert_false "an installed program is not reported" grep -q '\] sh is' <<< "$out"
assert_false "a present ~ path is not reported" grep -q 'ble.sh' <<< "$out"
assert_false "one present alternative is enough" grep -q 'nope-a' <<< "$out"
out=$(hop check fish 2>&1)
assert_false "shell-specific entries stay with their shell" grep -q 'thing.sh' <<< "$out"
assert_eq "" "$(HOP_QUIET=1 bash "$HOP" check bash 2>&1)" "HOP_QUIET silences the check"
assert_eq "" "$(BASHRC_QUIET=1 bash "$HOP" check bash 2>&1)" "BASHRC_QUIET silences the check"
hop check ksh > /dev/null 2>&1
assert_eq 2 "$?" "check with an unknown shell is a usage error"
rm -f -- "$CFG"

# help: sections, and the guide file with escape sequences removed.
printf '# My notes\n\tindented\x1b[31m red\n' > "$WORK/guide.txt"
printf '[hop.guide]\nfile = "%s"\n' "$WORK/guide.txt" > "$CFG"
out=$(hop help guide)
assert_contains "My notes" "$out" "the guide file is shown"
assert_false "headings lose their marker" grep -q '^# My notes' <<< "$out"
assert_false "escape sequences in the guide are not passed through" grep -q $'\e' <<< "$out"
cp -- "$WORK/guide.txt" "$XDG_CONFIG_HOME/easyutils/notes.txt"
printf '[hop.guide]\nfile = "notes.txt"\n' > "$CFG"
assert_contains "My notes" "$(hop help guide)" "a relative guide path is read next to hop.toml"
out=$(hop help)
for want in "Key bindings" "Shell menu" "Programs" "My notes"; do
  assert_contains "$want" "$out" "help shows $want"
done
hop help nope > /dev/null 2>&1
assert_eq 2 "$?" "an unknown help section is a usage error"
rm -f -- "$CFG"

# The menu lists the default first, then A-Z, and only installed shells.
mkdir -p -- "$WORK/shells"
for s in zsh fish bash nu; do
  printf '#!/bin/sh\n' > "$WORK/shells/$s"
  chmod +x -- "$WORK/shells/$s"
done
list=$(PATH=$WORK/shells:$PATH PICK_SHELL_CANDIDATES="zsh tcsh-not-here fish bash nu" PICK_SHELL_DEFAULT=fish \
  "$BASH" -c 'STD_TOOL=hop; source "$1/lib/std/core.sh"; std::core::import term log cli fs xdg toml config hop/model hop/menu
    hop::model::load /nonexistent; hop::menu::list' _ "$ROOT" 2>&1)
assert_contains "unknown shell" "$list" "an unknown candidate is refused"
list=$(PATH=$WORK/shells:$PATH PICK_SHELL_CANDIDATES="zsh fish bash nu nushell" PICK_SHELL_DEFAULT=fish \
  "$BASH" -c 'STD_TOOL=hop; source "$1/lib/std/core.sh"; std::core::import term log cli fs xdg toml config hop/model hop/menu
    hop::model::load /nonexistent; hop::menu::list | cut -d" " -f1 | tr "\n" " "' _ "$ROOT")
assert_eq "fish bash nushell zsh " "$list" "default first, then A-Z, nu and nushell once"
out=$(PICK_SHELL_CANDIDATES="bash" bash "$HOP" < /dev/null 2>&1)
assert_eq 1 "$?" "the menu needs two shells"
assert_contains "fewer than two" "$out" "too few shells are reported"
if setsid --help 2>&1 | grep -q -- --wait; then
  out=$(PATH=$WORK/shells:$PATH PICK_SHELL_CANDIDATES="bash zsh" setsid -w "$BASH" "$HOP" < /dev/null 2>&1)
  assert_eq 1 "$?" "the menu without a terminal fails"
  assert_contains "needs a terminal" "$out" "a missing terminal is reported"
fi

# init: every shell gets switch-shell and all seven default keys.
for shell in bash zsh fish nushell elvish xonsh pwsh tcsh; do
  out=$(hop init "$shell")
  assert_eq 0 "$?" "init $shell succeeds"
  assert_contains "switch-shell" "$out" "init $shell defines switch-shell"
  if [[ $shell == nushell ]]; then
    assert_contains "hop check" "$out" "init nushell, saved to a file, runs the check at start"
  else
    assert_false "init $shell checks in its own process, not a second hop" grep -q 'hop check' <<< "$out"
  fi
done
printf '[hop.check]\nrequired = ["hop-missing-xyz"]\noptional = []\n' > "$CFG"
err=$(hop init bash 2>&1 > "$WORK/init.out")
assert_contains "hop-missing-xyz is not installed" "$err" "init reports missing programs on stderr"
assert_false "init keeps the report out of the code it prints" grep -q 'hop-missing-xyz' "$WORK/init.out"
rm -f -- "$CFG"
out=$(hop init bash)
assert_contains "bind -m vi-insert -x '\"\\e[15~\": switch-shell'" "$out" "bash binds F5 in vi insert mode"
assert_contains "bind -m emacs -x '\"\\e[24~\": tmux'" "$out" "bash binds F12 in emacs mode"
assert_false "bash does not open the menu at start by default" grep -q '_HOP_STARTED' <<< "$out"
printf '[hop.menu]\nbash_start = true\n[hop.check]\non_start = false\n' > "$CFG"
out=$(hop init bash)
assert_contains "_HOP_STARTED" "$out" "bash_start opens the menu when bash starts"
assert_eq "" "$(hop init bash 2>&1 > /dev/null)" "on_start = false drops the check"
rm -f -- "$CFG"
assert_contains "bindkey -M viins '\\e[18~' _hop_bind_2" "$(hop init zsh)" "zsh binds F7 in viins"
assert_contains "keycode: f10" "$(hop init nushell)" "nushell binds F10"
assert_contains "edit:insert:binding[F11]" "$(hop init elvish)" "elvish binds F11"
assert_contains "(('f9',), 'mnn')" "$(hop init xonsh)" "xonsh binds F9"
assert_contains "_hop_bind F6 'hop keys'" "$(hop init pwsh)" "pwsh binds F6"
assert_contains "bindkey -s '^[[15~' '^A^Kswitch-shell\\n';" "$(hop init tcsh)" "tcsh binds F5"

printf '[hop.commands.q]\nkey = "alt+q"\nrun = "echo '"'"'it'"'"'s"\n' > "$CFG"
out=$(hop init bash)
bash -n <<< "$out"
assert_eq 0 "$?" "bash init with a quote in a command parses"
assert_contains "bind -m emacs -x '\"\\eq\": echo '\\''it'\\''s'" "$out" "bash quotes a command with a quote"
if command -v fish > /dev/null 2>&1; then
  hop init fish | fish --no-execute
  assert_eq 0 "$?" "fish init with a quote parses"
fi
rm -f -- "$CFG"

out=$(hop init bash)
bash -n <<< "$out"
assert_eq 0 "$?" "bash init parses"
out=$(bash --norc --noprofile -i -c 'eval "$(hop init bash)" 2> /dev/null; type -t switch-shell; bind -X -m vi-insert' 2> /dev/null)
assert_contains "function" "$out" "bash init defines switch-shell"
assert_contains "switch-shell" "$out" "bash init binds keys"
if command -v zsh > /dev/null 2>&1; then
  out=$(zsh -fic 'eval "$(hop init zsh)" 2> /dev/null; bindkey -M viins "\e[15~"' 2> /dev/null)
  assert_contains "_hop_bind_0" "$out" "zsh init binds F5"
fi
if command -v fish > /dev/null 2>&1; then
  out=$(fish -N -c 'hop init fish | source 2> /dev/null; functions -q switch-shell; and echo defined; bind -M insert | string match -q "*switch-shell*"; and echo bound' 2> /dev/null)
  assert_contains "defined" "$out" "fish init defines switch-shell"
  assert_contains "bound" "$out" "fish init binds keys"
fi
if command -v tcsh > /dev/null 2>&1; then
  out=$(tcsh -f -c 'eval "`hop init tcsh`"; alias switch-shell; bindkey' 2> /dev/null)
  assert_contains "hop switch tcsh" "$out" "tcsh init defines switch-shell"
  assert_contains "switch-shell" "$out" "tcsh init binds keys"
fi

test_finish
