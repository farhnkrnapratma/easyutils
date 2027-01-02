#!/usr/bin/env bash
set -uo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)
# shellcheck source=../lib/assert.sh
source -- "$ROOT/tests/lib/assert.sh"
RNM=$ROOT/bin/rnm

WORK=$(mktemp -d "${TMPDIR:-/tmp}/rnmtest.XXXXXX")
trap 'rm -rf -- "$WORK"' EXIT
export HOME=$WORK/home XDG_CONFIG_HOME=$WORK/cfg XDG_DATA_HOME=$WORK/data XDG_STATE_HOME=$WORK/state
mkdir -p -- "$HOME" "$WORK/tree"
T=$WORK/tree

build_tree()
{
  rm -rf -- "$T"
  mkdir -p -- "$T/Dir One/Sub Dir" "$T/.git"
  printf 'a' > "$T/My Photo (2024).JPG"
  printf 'b' > "$T/A B.txt"
  printf 'c' > "$T/a_b.txt"
  printf 'd' > "$T/Dir One/Sub Dir/File Name.txt"
  printf 'e' > "$T/notes 2024.05.12 meeting"
  printf 'f' > "$T/café Ünïcode.md"
  printf 'g' > "$T/$(printf 'line\nbreak name.txt')"
  printf 'h' > "$T/archive.tar.GZ"
  printf 'i' > "$T/.hidden File.md"
  printf 'j' > "$T/.git/Config Stuff"
  printf 'k' > "$T/LICENSE MIT"
}

snapshot()
{
  (cd -- "$T" && find . -mindepth 1 -print0 | LC_ALL=C sort -z | while IFS= read -r -d '' p; do
    printf '%s|%s\n' "$(stat -c %i -- "$p")" "$p"
  done)
}

build_tree
before=$(snapshot)

out=$(bash "$RNM" -n "$T" 2>&1)
assert_eq 0 "$?" "dry run succeeds"
assert_eq "$before" "$(snapshot)" "dry run changes nothing"
assert_contains "my-photo-2024.jpg" "$out" "dry run plans the photo rename"
assert_contains "a-b-1.txt" "$out" "colliding name gets a numeric suffix in the plan"
assert_false "dry run writes no journal" test -d "$XDG_STATE_HOME/easyutils/rnm/journal"

out=$(bash "$RNM" "$T" 2>&1)
assert_eq 0 "$?" "real run succeeds"
assert_true "photo renamed" test -f "$T/my-photo-2024.jpg"
assert_true "collision: first kept canonical name" test -f "$T/a-b.txt"
assert_true "collision: second gets suffix" test -f "$T/a-b-1.txt"
assert_true "nested name renamed" test -f "$T/dir-one/sub-dir/file-name.txt"
assert_true "dotted date name renamed" test -f "$T/notes-2024-05-12-meeting"
assert_true "newline becomes separator" test -f "$T/line-break-name.txt"
assert_true "tar.gz extension lowercased" test -f "$T/archive.tar.gz"
assert_true "hidden entries untouched" test -f "$T/.hidden File.md"
assert_true "excluded .git untouched" test -f "$T/.git/Config Stuff"
assert_true "excluded LICENSE untouched" test -f "$T/LICENSE MIT"
assert_eq 1 "$(find "$XDG_STATE_HOME/easyutils/rnm/journal" -name '*.jnl' | wc -l)" "one journal written"
journal=$(find "$XDG_STATE_HOME/easyutils/rnm/journal" -name '*.jnl')
assert_contains "E" "$(tail -1 "$journal")" "journal ends with a footer"

after_run=$(snapshot)
bash "$RNM" "$T" > /dev/null 2>&1
assert_eq 0 "$?" "second run on canonical tree succeeds"
assert_eq "$after_run" "$(snapshot)" "idempotent: second run changes nothing"

bash "$RNM" --rollback > "$WORK/rb.out" 2>&1
assert_eq 0 "$?" "rollback succeeds"
assert_eq "$before" "$(snapshot)" "rollback restores every name and inode"

bash "$RNM" --rollback > "$WORK/rb2.out" 2>&1
assert_eq 0 "$?" "second rollback is a no-op"

build_tree
before=$(snapshot)
bash "$RNM" "$T" > /dev/null 2>&1
mapfile -t jn < <(find "$XDG_STATE_HOME/easyutils/rnm/journal" -name '*.jnl' 2> /dev/null | LC_ALL=C sort)
if ((${#jn[@]} >= 1)); then
  j=${jn[${#jn[@]} - 1]}
  cp -- "$j" "$WORK/full.jnl"
  head -n -1 "$WORK/full.jnl" | head -n -2 > "$j"
  printf 'D\t3' >> "$j"
  bash "$RNM" --rollback last > "$WORK/crash.out" 2>&1
  assert_eq 0 "$?" "rollback of a journal truncated mid-run succeeds"
  assert_eq "$before" "$(snapshot)" "truncated journal still restores the tree"
else
  assert_eq 1 0 "expected exactly one journal for the crash test"
fi

build_tree
bash "$RNM" "$T" > /dev/null 2>&1
# The intruder exists before the original is removed, so it cannot reuse its inode.
printf 'intruder' > "$T/intruder.tmp"
rm -f -- "$T/a-b-1.txt"
mv -- "$T/intruder.tmp" "$T/a-b-1.txt"
bash "$RNM" --rollback > "$WORK/conf.out" 2>&1
assert_eq 1 "$?" "rollback refuses when a planned name holds a different file"
assert_contains "identity changed" "$(cat "$WORK/conf.out")" "conflict is explained"

bash "$RNM" --config "$WORK/none.toml" --history > "$WORK/hist.out" 2>&1
assert_eq 0 "$?" "history lists recorded runs"

printf 'schema = 1\n[rnm]\ncase = "shouting"\n' > "$WORK/bad.toml"
bash "$RNM" --config "$WORK/bad.toml" -n "$T" > /dev/null 2>&1
assert_eq 78 "$?" "invalid case style in config exits 78"

bash "$RNM" --snake-case -n "$T" > "$WORK/snake.out" 2>&1
assert_contains "my_photo_2024.jpg" "$(cat "$WORK/snake.out")" "--snake-case overrides the default"

bash "$RNM" -n "$WORK" 2> /dev/null
assert_eq 0 "$?" "dry run on a directory with nothing to rename"

assert_false "no rnm.toml exists yet" test -e "$XDG_CONFIG_HOME/easyutils/rnm.toml"
RNM_CFG_RNM_CASE=snake bash "$RNM" -n "$T" > "$WORK/env.out" 2>&1
assert_contains "my_photo_2024.jpg" "$(cat "$WORK/env.out")" "RNM_CFG_* applies without a config file"

printf 'schema = 1\n[core]\ncolor = "always"\n' > "$WORK/color.toml"
bash "$RNM" --config "$WORK/color.toml" -n "$T" > "$WORK/color.out" 2>&1
assert_contains $'\e[' "$(cat "$WORK/color.out")" "core.color = always colours rnm output"

build_tree_big()
{
  rm -rf -- "$T"
  mkdir -p -- "$T"
  local i
  for ((i = 0; i < 300; i++)); do
    printf 'x' > "$T/File Number $i.TXT"
  done
}
build_tree_big
before_big=$(snapshot)
bash "$RNM" "$T" > /dev/null 2>&1 &
rnm_pid=$!
for ((tries = 0; tries < 400; tries++)); do
  jf=$(find "$XDG_STATE_HOME/easyutils/rnm/journal" -name '*.jnl' -newer "$WORK/tree" 2> /dev/null | sort | tail -1)
  done_lines=0
  if [[ -n $jf ]]; then
    done_lines=$(grep -c '^D' "$jf" 2> /dev/null)
    done_lines=${done_lines:-0}
  fi
  if ((done_lines >= 40)); then
    break
  fi
  sleep 0.01
done
kill -9 "$rnm_pid" 2> /dev/null
wait "$rnm_pid" 2> /dev/null
bash "$RNM" --rollback last > "$WORK/kill.out" 2>&1
assert_eq 0 "$?" "rollback after SIGKILL mid-run succeeds"
assert_eq "$before_big" "$(snapshot)" "SIGKILL mid-run is fully undone"

snap_before=$(snapshot)
bash "$RNM" -d "$T" > "$WORK/d.out" 2>&1
assert_eq 0 "$?" "deprecated -d still runs as a dry run"
assert_contains "deprecated" "$(cat "$WORK/d.out")" "-d prints a deprecation warning"
assert_eq "$snap_before" "$(snapshot)" "-d changed nothing"

rm -rf -- "$T"
mkdir -p -- "$T"
printf 'x' > "$T/$(printf 'evil\nname.txt')"
printf 'y' > "$T/$(printf 'esc\033[2Jname.txt')"
bash "$RNM" -n "$T" > "$WORK/ctl.out" 2>&1
rename_lines=$(grep -c '^\[rename\]' "$WORK/ctl.out")
assert_eq 2 "$rename_lines" "control-character names are planned on one line each"
assert_false "no raw escape byte reaches the output" grep -q $'\033' "$WORK/ctl.out"
assert_contains "\$'" "$(cat "$WORK/ctl.out")" "newline name is shown quoted"

rm -rf -- "$T" "$XDG_STATE_HOME/easyutils/rnm/journal"
mkdir -p -- "$T/Dir One/Sub Dir" "$XDG_STATE_HOME/easyutils/rnm"
printf 'x' > "$T/Dir One/Sub Dir/File Name.txt"
printf 'y' > "$T/Top File.txt"
LOGS=$XDG_STATE_HOME/easyutils/rnm
: > "$LOGS/rnm-20000101.log"
touch -d '30 days ago' -- "$LOGS/rnm-20000101.log"
: > "$LOGS/rnm-20000102.log"
nested_before=$(snapshot)
bash "$RNM" "$T" > /dev/null 2>&1
assert_false "logs older than core.log_retention are removed" test -e "$LOGS/rnm-20000101.log"
assert_true "recent logs are kept" test -e "$LOGS/rnm-20000102.log"
run_id=$(basename -- "$(ls "$LOGS/journal/"*.jnl)" .jnl)
bash "$RNM" --rollback -n > "$WORK/nested.out" 2>&1
assert_eq 0 "$?" "a dry-run rollback of renamed directories finds no conflicts"
assert_contains "4 would be restored, 0 already original, 0 conflict(s)" "$(cat "$WORK/nested.out")" "the dry run plans every nested restore"
assert_contains "rolling back $run_id in" "$(cat "$WORK/nested.out")" "the rollback log names the run ID"
bash "$RNM" --rollback > /dev/null 2>&1
assert_eq "$nested_before" "$(snapshot)" "the real rollback restores the nested tree"

# A stand-in for another process: right before mv targets $RNM_TEST_PLANT, a different file appears there.
mkdir -p -- "$WORK/shim"
cat > "$WORK/shim/mv" << SHIM
#!/usr/bin/env bash
dest=\${!#}
if [[ -n \${RNM_TEST_PLANT-} && \$dest == "\$RNM_TEST_PLANT" ]]; then
  rm -f -- "\$dest"
  printf planted > "\$dest"
fi
exec $(command -v mv) "\$@"
SHIM
chmod +x -- "$WORK/shim/mv"

P=$WORK/plant
rm -rf -- "$P"
mkdir -p -- "$P"
printf original > "$P/Foo.txt"
# A second link with the new name makes rnm plan a case rename, as on a case-insensitive file system.
ln -- "$P/Foo.txt" "$P/foo.txt"
PATH=$WORK/shim:$PATH RNM_TEST_PLANT=$P/foo.txt bash "$RNM" "$P" > "$WORK/plant.out" 2>&1
assert_eq "planted" "$(cat -- "$P/foo.txt")" "a case rename does not overwrite a file that appeared at the new name"
assert_contains "cannot rename" "$(cat "$WORK/plant.out")" "the refused case rename is reported"
assert_eq "original" "$(cat -- "$P/Foo.txt")" "a refused case rename puts the file back under its old name"
assert_eq "" "$(find "$P" -name '.rnm-tmp.*')" "no temporary name is left behind"

rm -rf -- "$P"
mkdir -p -- "$P"
printf original > "$P/My File.txt"
bash "$RNM" "$P" > /dev/null 2>&1
assert_true "the plain rename ran" test -f "$P/my-file.txt"
PATH=$WORK/shim:$PATH RNM_TEST_PLANT="$P/My File.txt" bash "$RNM" --rollback > "$WORK/plant-rb.out" 2>&1
assert_eq 1 "$?" "rollback reports a restore it could not do"
assert_eq "planted" "$(cat -- "$P/My File.txt")" "rollback does not overwrite a file that appeared at the original name"
assert_eq "original" "$(cat -- "$P/my-file.txt")" "the renamed file is kept"

# A date that reports another second than the journal's own clock must not change the run ID.
mkdir -p -- "$WORK/dateshim"
# shellcheck disable=SC2016 # the shim's own "$1" and "$@" are meant literally
printf '#!/bin/sh\ncase "$1" in +%%Y%%m%%d-%%H%%M%%S) echo 20000101-000000 ;; *) exec %s "$@" ;; esac\n' "$(command -v date)" > "$WORK/dateshim/date"
chmod +x -- "$WORK/dateshim/date"
P=$WORK/idrun
rm -rf -- "$P" "$XDG_STATE_HOME/easyutils/rnm/journal"
mkdir -p -- "$P"
printf x > "$P/Some File.txt"
PATH=$WORK/dateshim:$PATH bash "$RNM" "$P" > "$WORK/id.out" 2>&1
shown_id=$(sed -n 's/.*journal \([^:]*\): .*/\1/p' "$WORK/id.out")
assert_true "the run ID in the log names a journal file" test -f "$XDG_STATE_HOME/easyutils/rnm/journal/$shown_id.jnl"
bash "$RNM" --rollback "$shown_id" > /dev/null 2>&1
assert_eq 0 "$?" "rnm --rollback with the logged run ID succeeds"
assert_true "that rollback restores the name" test -f "$P/Some File.txt"

test_finish
