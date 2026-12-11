#!/usr/bin/env bash
set -uo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)
# shellcheck source=../lib/assert.sh
source -- "$ROOT/tests/lib/assert.sh"
RNM=$ROOT/bin/rnm

WORK=$(mktemp -d "${TMPDIR:-/tmp}/rnmprop.XXXXXX")
trap 'rm -rf -- "$WORK"' EXIT
export HOME=$WORK/home XDG_CONFIG_HOME=$WORK/cfg XDG_DATA_HOME=$WORK/data
mkdir -p -- "$HOME"
T=$WORK/tree

POOL=(
  'My Photo.JPG' 'my-photo.jpg' 'A B' 'a-b' 'a_b' 'A_B'
  'Café Ünï.md' 'CAFÉ ÜNÏ.md' 'x y.tar.GZ' 'notes 2024.05.12 meeting'
  $'line\nbreak' $'tab\tname' '  spaces  ' 'dot.name.Txt' 'UPPER' 'upper'
  'emoji 🙂 file' 'v1.2.3 final' 'end.' '-dash start' "quote'name\""
  'Dir One' 'Sub Dir' '.Hidden X' 'LICENSE MIT'
)

snapshot()
{
  (cd -- "$T" && find . -mindepth 1 -print0 | LC_ALL=C sort -z | while IFS= read -r -d '' p; do
    printf '%s|%s|%s\n' "$(stat -c %i -- "$p")" "$(stat -c %F -- "$p")" "$p"
  done)
}

pick()
{
  printf '%s' "${POOL[RANDOM % ${#POOL[@]}]}"
}

build_random_tree()
{
  rm -rf -- "$T"
  mkdir -p -- "$T"
  local n i dir name
  n=$((RANDOM % 16 + 6))
  for ((i = 0; i < n; i++)); do
    dir=$T
    if ((RANDOM % 3 == 0)); then
      name=$(pick)
      mkdir -p -- "$T/$name" 2> /dev/null
      dir=$T/$name
      [[ -d $dir && ! -L $dir ]] || dir=$T
    fi
    name=$(pick)
    [[ -e $dir/$name || -L $dir/$name ]] && continue
    if ((RANDOM % 7 == 0)); then
      ln -s -- "$T" "$dir/$name" 2> /dev/null
    else
      printf 'content %d' "$i" > "$dir/$name" 2> /dev/null
    fi
  done
}

renames_of()
{
  printf '%s\n' "$1" | grep -E '^\[(rename|case)\]' || true
}

RANDOM=20260113
iterations=25
for ((iter = 1; iter <= iterations; iter++)); do
  export XDG_STATE_HOME=$WORK/state/$iter
  build_random_tree
  before=$(snapshot)

  dry=$(bash "$RNM" -n "$T" 2>&1)
  dry_rc=$?
  assert_eq 0 "$dry_rc" "iteration $iter: dry run succeeds"
  assert_eq "$before" "$(snapshot)" "iteration $iter: dry run changes nothing"

  real=$(bash "$RNM" "$T" 2>&1)
  assert_eq 0 "$?" "iteration $iter: real run succeeds"
  assert_eq "$(renames_of "$dry")" "$(renames_of "$real")" "iteration $iter: dry-run plan equals the real plan"

  again=$(bash "$RNM" -n "$T" 2>&1)
  assert_eq "" "$(renames_of "$again")" "iteration $iter: a second run plans nothing"

  bash "$RNM" --rollback last > /dev/null 2>&1
  assert_eq 0 "$?" "iteration $iter: rollback succeeds"
  assert_eq "$before" "$(snapshot)" "iteration $iter: rollback restores every name, type and inode"

  bash "$RNM" --rollback last > /dev/null 2>&1
  assert_eq "$before" "$(snapshot)" "iteration $iter: a second rollback changes nothing"
done

test_finish
