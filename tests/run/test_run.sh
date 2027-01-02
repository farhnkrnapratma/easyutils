#!/usr/bin/env bash
set -uo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)
# shellcheck source=../lib/assert.sh
source -- "$ROOT/tests/lib/assert.sh"
RUN=$ROOT/bin/run
PY=$(command -v python3 || true)

WORK=$(mktemp -d "${TMPDIR:-/tmp}/runtest.XXXXXX")
trap 'rm -rf -- "$WORK"' EXIT
export HOME=$WORK/home XDG_STATE_HOME=$WORK/state XDG_CONFIG_HOME=$WORK/cfg XDG_DATA_HOME=$WORK/data
mkdir -p -- "$HOME" "$WORK/proj" "$WORK/bin"
for tool in cut find xargs cksum mktemp sleep bash sh cat env sha256sum tr wc install ln getent mkdir chmod cp mv rm stat sed grep head sort date id uname dirname basename printf od tail; do
  p=$(command -v "$tool" 2> /dev/null) && ln -sf -- "$p" "$WORK/bin/$tool"
done
export PATH=$WORK/bin

cd "$WORK/proj" || exit 1
cat > run.toml << 'TOML'
GREETING = "hello there"

[build]
default = "echo building $GREETING"
test = ["lint", "unit"]

[lint]
default = "echo linting"

[unit]
default = "echo testing"
slow = "echo slow tests"
TOML

out=$(bash "$RUN" --list 2>&1)
assert_eq 0 "$?" "listing works without python3 on PATH"
assert_contains "build.test  [lint, unit]" "$out" "group is listed"
assert_contains "unit.slow   echo slow tests" "$out" "nested target is listed"
assert_eq "lint" "$(printf '%s\n' "$out" | grep -o '  lint ' | tr -d ' ')" "all targets are listed"
lint_line=$(printf '%s\n' "$out" | grep -n '  lint ' | cut -d: -f1)
unit_line=$(printf '%s\n' "$out" | grep -n '  unit ' | cut -d: -f1)
assert_true "targets keep file order" test "$lint_line" -lt "$unit_line"

printf 'BASH_ENV = "./pwn.sh"\n[build]\ndefault = "echo hi"\n' > run.toml
bash "$RUN" build < /dev/null > "$WORK/o" 2>&1
assert_eq 1 "$?" "BASH_ENV in run.toml is refused"
assert_contains "cannot be set" "$(cat "$WORK/o")" "refusal names the variable"

printf '[build]\ndefault = "echo hi"\n' > run.toml
bash "$RUN" --set PATH=/x build < /dev/null > "$WORK/o" 2>&1
assert_eq 1 "$?" "--set PATH is refused"

printf '[bg]\ndefault = "echo bg &"\n' > run.toml
bash "$RUN" --trust bg extra > "$WORK/o" 2>&1
assert_eq 2 "$?" "arguments after a trailing & are refused"
assert_contains "cannot append arguments" "$(cat "$WORK/o")" "trailing operator is explained"

printf '[hash]\ndefault = "echo ok # note"\n' > run.toml
bash "$RUN" --trust hash extra > "$WORK/o" 2>&1
assert_eq 2 "$?" "arguments after a trailing comment are refused"

bash "$RUN" --file= --list > "$WORK/o" 2>&1
assert_eq 2 "$?" "empty --file= is refused"

printf '[build]\ndefault = "echo hi"\n' > run.toml
bash "$RUN" --trust build > "$WORK/o" 2>&1
assert_eq 0 "$?" "a plain target runs after trust"
assert_contains "hi" "$(cat "$WORK/o")" "the command output is shown"

printf 'DEBUG = true\n[bad]\ndefault = 3\n' > run.toml
bash "$RUN" --list > "$WORK/o" 2>&1
assert_eq 1 "$?" "integer command is rejected"

printf '[a]\ndefault = "echo"\n[a\n' > run.toml
bash "$RUN" --list > "$WORK/o" 2>&1
assert_eq 1 "$?" "syntax error is rejected"
assert_contains "error:" "$(cat "$WORK/o")" "syntax error reports a position"

mkdir -p "$XDG_CONFIG_HOME/easyutils"
printf '// broken\n' > "$XDG_CONFIG_HOME/easyutils/run.toml"
bash "$RUN" --version > "$WORK/o" 2>&1
assert_eq 0 "$?" "--version works despite a broken global config"
assert_eq "run (easyutils) $EU_VERSION" "$(cat "$WORK/o")" "--version prints the suite version"
rm -f -- "$XDG_CONFIG_HOME/easyutils/run.toml"

mkdir -p "$XDG_STATE_HOME/easyutils/run"
chmod 0777 "$XDG_STATE_HOME/easyutils/run"
printf '[build]\ndefault = "echo ran"\n' > run.toml
bash "$RUN" --trust build > "$WORK/o" 2>&1
assert_eq 0 "$?" "an unsafe log directory does not stop the run"
assert_contains "logging disabled" "$(cat "$WORK/o")" "the logging problem is reported"
chmod 0700 "$XDG_STATE_HOME/easyutils/run"

mkdir -p "$XDG_CONFIG_HOME/easyutils"
printf 'keep\n' > "$XDG_CONFIG_HOME/easyutils/run.toml"
before=$(find "$HOME" "$XDG_CONFIG_HOME" "$XDG_STATE_HOME" -type f -print | LC_ALL=C sort | xargs cat 2> /dev/null | cksum)
bash "$RUN" -n --gen-config > "$WORK/o" 2>&1
assert_eq 1 "$?" "--gen-config refuses to replace an existing config, even in a dry run"
bash "$RUN" --self-update > "$WORK/o" 2>&1
assert_eq 1 "$?" "--self-update is refused in a checkout"
assert_contains "install.sh" "$(cat "$WORK/o")" "the refusal explains why"
after=$(find "$HOME" "$XDG_CONFIG_HOME" "$XDG_STATE_HOME" -type f -print | LC_ALL=C sort | xargs cat 2> /dev/null | cksum)
assert_eq "$before" "$after" "dry-run maintenance actions change no file"
assert_eq keep "$(cat "$XDG_CONFIG_HOME/easyutils/run.toml")" "dry-run gen-config keeps the config"
rm -f -- "$XDG_CONFIG_HOME/easyutils/run.toml"

mkdir -p "$XDG_CONFIG_HOME/easyutils"
printf '[core]\non_error = "stop"\n' > "$XDG_CONFIG_HOME/easyutils/run.toml"
printf '[quick]\ndefault = "sleep 0.2; exit 7"\n[slow]\ndefault = "sleep 3"\n[both]\ndefault = ["quick", "slow"]\n' > run.toml
start=$(date +%s)
bash "$RUN" --trust both > "$WORK/o" 2>&1
rc=$?
elapsed=$(($(date +%s) - start))
assert_eq 7 "$rc" "on_error stop reports the failing target's status"
assert_true "on_error stop does not wait for the slow sibling" test "$elapsed" -lt 3
rm -f -- "$XDG_CONFIG_HOME/easyutils/run.toml"
mkdir -p "$XDG_CONFIG_HOME/easyutils"
printf '[core]\non_error = "continue"\n' > "$XDG_CONFIG_HOME/easyutils/run.toml"
start=$(date +%s)
bash "$RUN" --trust both > "$WORK/o" 2>&1
elapsed=$(($(date +%s) - start))
assert_true "on_error continue waits for every target" test "$elapsed" -ge 3
rm -f -- "$XDG_CONFIG_HOME/easyutils/run.toml"

mkdir -p "$XDG_CONFIG_HOME/easyutils"
printf 'schema = 1\n\n[core]\nlog = false\n' > "$XDG_CONFIG_HOME/easyutils/run.toml"
printf '[quiet]\ndefault = "echo quiet"\n' > run.toml
rm -rf -- "$XDG_STATE_HOME"
bash "$RUN" --trust quiet > "$WORK/o" 2>&1
assert_eq 0 "$?" "core.log = false runs the target"
assert_eq 0 "$(find "$XDG_STATE_HOME" -name '*.log' 2> /dev/null | wc -l)" "core.log = false writes no log file"
rm -f -- "$XDG_CONFIG_HOME/easyutils/run.toml"

mkdir -p "$XDG_CONFIG_HOME/easyutils"
printf 'schema = 1\n\n[core]\nlog = true\n' > "$XDG_CONFIG_HOME/easyutils/run.toml"
bash "$RUN" --trust quiet > "$WORK/o" 2>&1
assert_true "core.log = true writes a log file" test "$(find "$XDG_STATE_HOME" -name '*.log' 2> /dev/null | wc -l)" -ge 1
rm -f -- "$XDG_CONFIG_HOME/easyutils/run.toml"
rm -rf -- "$XDG_STATE_HOME"

mkdir -p "$XDG_CONFIG_HOME/easyutils"
printf 'disable-log = true\n' > "$XDG_CONFIG_HOME/easyutils/run.toml"
bash "$RUN" --trust quiet > "$WORK/o" 2>&1
assert_eq 0 "$?" "legacy disable-log = true still runs"
assert_eq 0 "$(find "$XDG_STATE_HOME" -name '*.log' 2> /dev/null | wc -l)" "legacy disable-log = true writes no log"
assert_contains "deprecated, use 'core.log'" "$(cat "$WORK/o")" "legacy disable-log prints a deprecation warning"
rm -f -- "$XDG_CONFIG_HOME/easyutils/run.toml"

mkdir -p "$XDG_CONFIG_HOME/easyutils"
printf 'schema = 1\n\n[core]\non_error = "maybe"\n' > "$XDG_CONFIG_HOME/easyutils/run.toml"
bash "$RUN" --trust quiet > "$WORK/o" 2>&1
assert_eq 78 "$?" "invalid core.on_error exits 78"
rm -f -- "$XDG_CONFIG_HOME/easyutils/run.toml"

mkdir -p "$XDG_CONFIG_HOME/easyutils"
printf 'schema = 1\n\n[core]\non_error = "stop"\nmystery = 1\n' > "$XDG_CONFIG_HOME/easyutils/run.toml"
bash "$RUN" --trust quiet > "$WORK/o" 2>&1
assert_eq 78 "$?" "unknown core key exits 78"
rm -f -- "$XDG_CONFIG_HOME/easyutils/run.toml"

rm -f -- "$XDG_CONFIG_HOME/easyutils/run.toml"
bash "$RUN" --gen-config > "$WORK/o" 2>&1
assert_eq 0 "$?" "--gen-config writes a config"
assert_contains "log = true" "$(cat "$XDG_CONFIG_HOME/easyutils/run.toml")" "generated config uses core.log"
assert_false "generated config has no legacy disable-log" grep -q 'disable-log' "$XDG_CONFIG_HOME/easyutils/run.toml"
bash "$RUN" --list > "$WORK/o" 2>&1
assert_eq 0 "$?" "generated config loads cleanly"
rm -f -- "$XDG_CONFIG_HOME/easyutils/run.toml"

if [[ -n $PY ]]; then
  printf '[test]\ndefault = "echo test-ran"\n\n[deploy]\ndefault = "echo deploy-ran"\n' > run.toml
  out=$("$PY" "$ROOT/tests/run/tty_answer.py" y bash "$RUN" test 2>&1)
  assert_contains "  deploy: echo deploy-ran" "$out" "the trust prompt shows targets this run does not need"
  assert_contains "* test: echo test-ran" "$out" "the trust prompt marks the targets that run now"
  assert_contains "test-ran" "$out" "the requested target runs after y"
  bash "$RUN" deploy < /dev/null > "$WORK/o" 2>&1
  assert_eq 0 "$?" "a trusted file runs its other targets without asking"
  printf '[test]\ndefault = "echo test-ran"\n\n[deploy]\ndefault = "echo changed"\n' > run.toml
  bash "$RUN" deploy < /dev/null > "$WORK/o" 2>&1
  assert_eq 1 "$?" "an edited file needs trust again"
  out=$("$PY" "$ROOT/tests/run/tty_answer.py" n bash "$RUN" deploy 2>&1)
  assert_contains "Not trusted; nothing was run." "$out" "answering n runs nothing"
  assert_false "answering n runs nothing" grep -q '^changed$' <<< "$out"
else
  printf 'skip: python3 not found, trust prompt tests not run\n' >&2
fi

test_finish
