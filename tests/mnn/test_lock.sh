#!/usr/bin/env bash
set -uo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)
# shellcheck source=../lib/assert.sh
source -- "$ROOT/tests/lib/assert.sh"
MNN=$ROOT/bin/mnn

WORK=$(mktemp -d "${TMPDIR:-/tmp}/mnnlock.XXXXXX")
trap 'rm -rf -- "$WORK"' EXIT
export HOME=$WORK/home XDG_CONFIG_HOME=$WORK/cfg XDG_STATE_HOME=$WORK/state
mkdir -p -- "$HOME" "$WORK/bin" "$XDG_STATE_HOME/easyutils/mnn"
export PATH=$WORK/bin:$PATH
printf '#!/bin/sh\necho ok\n' > "$WORK/bin/uv"
chmod 755 "$WORK/bin/uv"
LOCK=$XDG_STATE_HOME/easyutils/mnn/mnn.lock

bash -c '
  exec 9>> "$1"
  flock 9
  sleep 8
' _ "$LOCK" &
holder=$!
for _ in $(seq 100); do
  flock -n "$LOCK" -c true 2> /dev/null || break
  sleep 0.1
done
bash "$MNN" --disable-log uv > "$WORK/out" 2>&1
rc=$?
assert_eq 1 "$rc" "a second run is refused while another run holds the lock"
assert_contains "holds the lock" "$(cat "$WORK/out")" "the refusal names the lock"
kill "$holder" 2> /dev/null
wait "$holder" 2> /dev/null || true

bash "$MNN" --disable-log uv > "$WORK/out2" 2>&1
assert_eq 0 "$?" "the lock is released when the holder exits"

bash -c '
  source "$1"
  std::core::import lock
  command() {
    if [[ $1 == -v && $2 == flock ]]; then return 1; fi
    builtin command "$@"
  }
  std::lock::try "$2" || exit 10
  std::lock::try "$2" && exit 11
  std::lock::release || exit 12
  std::lock::try "$2" || exit 13
  std::lock::release || exit 14
' _ "$ROOT/lib/std/core.sh" "$LOCK"
assert_eq 0 "$?" "fallback lock contention is nonfatal and the lock can be reacquired"

printf '#!/bin/sh\ncase "$*" in *list*) exit 0 ;; esac\nif [ -f "%s/once" ]; then exit 0; fi\ntouch "%s/once"\nsleep 317\n' "$WORK" "$WORK" > "$WORK/bin/uv"
chmod 755 "$WORK/bin/uv"
bash "$MNN" --disable-log uv < /dev/null > "$WORK/out3" 2>&1 &
mnn_pid=$!
for _ in $(seq 50); do
  [[ -f $WORK/once ]] && break
  sleep 0.1
done
kill -9 "$mnn_pid" 2> /dev/null
wait "$mnn_pid" 2> /dev/null || true
bash "$MNN" --disable-log uv > "$WORK/out4" 2>&1
assert_eq 0 "$?" "a step still running after mnn is killed does not keep the lock"
assert_false "no refusal after a killed run" grep -q 'holds the lock' "$WORK/out4"
ps -eo pid,args | awk '/^[0-9 ]*sleep 317$/ {print $1}' | xargs -r kill 2> /dev/null

test_finish
