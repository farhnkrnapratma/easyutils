#!/usr/bin/env bash
set -uo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)
# shellcheck source=../lib/assert.sh
source -- "$ROOT/tests/lib/assert.sh"

if ! command -v dbus-daemon > /dev/null 2>&1 || ! python3 -c 'import dbus, gi' > /dev/null 2>&1 || ! command -v notify-send > /dev/null 2>&1; then
  printf 'test_notify.sh: skipped (needs dbus-daemon, python3 dbus and gi, notify-send)\n'
  exit 0
fi

WORK=$(mktemp -d "${TMPDIR:-/tmp}/notifytest.XXXXXX")
BUSPID=
SRVPID=
cleanup()
{
  [[ -n $SRVPID ]] && kill "$SRVPID" 2> /dev/null
  [[ -n $BUSPID ]] && kill "$BUSPID" 2> /dev/null
  rm -rf -- "$WORK"
}
trap cleanup EXIT

ADDR=$(
  dbus-daemon --session --nofork --print-address=1 --print-pid=1 > "$WORK/bus.out" 2>&1 &
  echo $!
)
BUSPID=$ADDR
for _ in $(seq 50); do
  [[ -s $WORK/bus.out ]] && break
  sleep 0.1
done
DBUS_SESSION_BUS_ADDRESS=$(head -n1 "$WORK/bus.out")
export DBUS_SESSION_BUS_ADDRESS
python3 "$ROOT/tests/notify/fake_notifyd.py" "$WORK/received.log" > "$WORK/srv.err" 2>&1 &
SRVPID=$!
sleep 2

# shellcheck source=../../lib/std/core.sh
source -- "$ROOT/lib/std/core.sh"; std::core::import notify
NOTIFY_DRY_RUN=0
NOTIFY_BACKEND=std::notify::send std::notify::send low mnn-job "mnn: 3 updated" "uv & bun <ok>"
NOTIFY_BACKEND=dbus std::notify::send critical mnn-job "mnn: failed" "cargo exit 1"
sleep 1

received=$(cat "$WORK/received.log" 2> /dev/null)
assert_contains "mnn: 3 updated" "$received" "notify-send delivers its summary over D-Bus"
assert_contains "uv and bun  ok" "$received" "ampersand and angle brackets are sanitised before sending"
assert_contains "mnn|software-update-available|mnn: failed|cargo exit 1" "$received" "dbus backend delivers app, icon, summary and body"
test_finish
