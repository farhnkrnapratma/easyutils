#!/usr/bin/env bash
set -uo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)
# shellcheck source=../lib/assert.sh
source -- "$ROOT/tests/lib/assert.sh"
MNN=$ROOT/bin/mnn

WORK=$(mktemp -d "${TMPDIR:-/tmp}/mnnfeat.XXXXXX")
trap 'rm -rf -- "$WORK"' EXIT
export HOME=$WORK/home XDG_CONFIG_HOME=$WORK/cfg XDG_DATA_HOME=$WORK/data XDG_STATE_HOME=$WORK/state
mkdir -p -- "$HOME" "$WORK/bin" "$WORK/cfg/easyutils"
export PATH=$WORK/bin:$PATH
export NOTIFY_BACKEND=none

shim()
{
  local name=$1 body=$2
  printf '#!/bin/sh\n%s\n' "$body" > "$WORK/bin/$name"
  chmod 755 "$WORK/bin/$name"
}

shim mytool "echo \"mytool \$*\" >> \"$WORK/calls.log\""
shim npm "if [ \"\$1\" = outdated ]; then echo 'pkg-a 1.0 2.0'; echo 'pkg-b 1.0 2.0'; exit 1; fi; echo \"npm \$*\" >> \"$WORK/calls.log\""

cat > "$WORK/cfg/easyutils/mnn.toml" << TOML
schema = 1

[[mnn.custom]]
name = "mytool"
detect = "mytool"
command = ["mytool", "self-update"]
TOML

run()
{
  bash "$MNN" "$@" < /dev/null > "$WORK/out" 2>&1
}

run --disable-log mytool
assert_eq 0 "$?" "custom target runs"
assert_eq "mytool self-update" "$(cat "$WORK/calls.log")" "custom command is run as argv"

run -n mytool
assert_contains "[dry-run] mytool: Running custom command mytool" "$(cat "$WORK/out")" "custom target dry run shows its command"

printf '[[mnn.custom]]\nname = "npm"\ndetect = "mytool"\ncommand = ["mytool"]\n' > "$WORK/cfg/easyutils/mnn.toml"
run -n --list-targets
assert_eq 1 "$?" "custom name colliding with a built-in target is rejected"
assert_contains "collides with a built-in" "$(cat "$WORK/out")" "collision is explained"

printf '[[mnn.custom]]\nname = "x"\n' > "$WORK/cfg/easyutils/mnn.toml"
run --list-targets
assert_eq 1 "$?" "custom target without a command is rejected"

printf 'schema = 1\n' > "$WORK/cfg/easyutils/mnn.toml"
rm -f -- "$WORK/calls.log"
run -n npm
assert_contains "simulation reports 2 line(s)" "$(cat "$WORK/out")" "dry run runs the read-only simulation"
assert_false "simulation does not run the update" test -e "$WORK/calls.log"

cat > "$WORK/bin/npm" << SH
#!/bin/sh
if [ "\$1" = outdated ]; then echo 'pkg-a 1.0 2.0'; echo 'pkg-b 1.0 2.0'; exit 1; fi
if [ "\$1" = ls ]; then echo 'pkg@1.0'; exit 0; fi
echo "npm start \$(date +%s%N)" >> "$WORK/timing.log"
sleep 1
echo "npm end \$(date +%s%N)" >> "$WORK/timing.log"
SH
chmod 755 "$WORK/bin/npm"
for t in pnpm uv; do
  cat > "$WORK/bin/$t" << SH
#!/bin/sh
case "\$*" in
  *outdated*) echo 'pkg-a 1.0 2.0'; exit 1 ;;
  *--dry-run*) echo 'Would upgrade test'; exit 0 ;;
  *list*|*"ls -g"*) echo marker; exit 0 ;;
esac
echo "$t start \$(date +%s%N)" >> "$WORK/timing.log"
sleep 1
echo "$t end \$(date +%s%N)" >> "$WORK/timing.log"
SH
  chmod 755 "$WORK/bin/$t"
done
rm -f -- "$WORK/timing.log"
run --disable-log -P npm pnpm uv
assert_eq 0 "$?" "parallel run succeeds"
npm_s=$(grep '^npm start' "$WORK/timing.log" | awk '{print $3}')
npm_e=$(grep '^npm end' "$WORK/timing.log" | awk '{print $3}')
pnpm_s=$(grep '^pnpm start' "$WORK/timing.log" | awk '{print $3}')
pnpm_e=$(grep '^pnpm end' "$WORK/timing.log" | awk '{print $3}')
uv_s=$(grep '^uv start' "$WORK/timing.log" | awk '{print $3}')
if ((npm_s < pnpm_e && pnpm_s < npm_e)); then
  assert_true "parallel mode runs npm and pnpm at the same time" true
else
  assert_true "parallel mode runs npm and pnpm at the same time" false
fi
if ((uv_s < npm_e && uv_s < pnpm_e)); then
  assert_true "parallel mode starts uv while npm and pnpm run" true
else
  assert_true "parallel mode starts uv while npm and pnpm run" false
fi

mkdir -p "$WORK/loopcfg/easyutils"
printf 'schema = 1\n[[job]]\nname = "hourly"\nkind = "mnn"\ntargets = ["npm"]\ndates = "hourly"\n' > "$WORK/loopcfg/easyutils/mnn.toml"
cat > "$WORK/bin/sleep" << SH
#!/bin/sh
echo "\$1" >> "$WORK/sleep.log"
n=\$(wc -l < "$WORK/sleep.log")
if [ "\$n" -ge 2 ]; then exit 99; fi
exit 0
SH
chmod 755 "$WORK/bin/sleep"
rm -f -- "$WORK/sleep.log" "$WORK/calls.log"
XDG_CONFIG_HOME=$WORK/loopcfg XDG_STATE_HOME=$WORK/state2 bash "$MNN" --scheduler hourly --disable-log > "$WORK/loop.out" 2>&1
assert_eq 99 "$?" "scheduler loop waits, then stops at the second wait"
delay=$(head -n1 "$WORK/sleep.log")
assert_true "first wait is at most one hour" test "$delay" -ge 1 -a "$delay" -le 3600
assert_true "the job ran once between waits" grep -q "npm start" "$WORK/timing.log"
assert_true "second wait is also bounded" test "$(sed -n 2p "$WORK/sleep.log")" -ge 1 -a "$(sed -n 2p "$WORK/sleep.log")" -le 3600

bash "$MNN" --self-update > "$WORK/self.out" 2>&1
assert_eq 1 "$?" "--self-update is refused in a checkout"
assert_contains "install.sh" "$(cat "$WORK/self.out")" "the refusal explains why"
assert_false "uninstall removes the library" test -e "$XDG_DATA_HOME/archive-tools/lib"

printf '#!/bin/sh\necho "uv start" >> "%s/stop.log"\nsleep 3\necho "uv end" >> "%s/stop.log"\n' "$WORK" "$WORK" > "$WORK/bin/uv"
chmod 755 "$WORK/bin/uv"
printf '#!/bin/sh\necho "bun ran" >> "%s/stop.log"\n' "$WORK" > "$WORK/bin/bun"
chmod 755 "$WORK/bin/bun"
rm -f -- "$WORK/stop.log"
bash "$MNN" --disable-log uv bun > "$WORK/stop.out" 2>&1 &
mnn_pid=$!
for _ in $(seq 100); do
  grep -q "uv start" "$WORK/stop.log" 2> /dev/null && break
  sleep 0.1
done
kill -TERM "$mnn_pid"
wait "$mnn_pid"
stop_rc=$?
assert_eq 130 "$stop_rc" "a stop request exits with 130"
assert_contains "uv end" "$(cat "$WORK/stop.log")" "the step in progress finishes after a stop request"
assert_false "no new step starts after a stop request" grep -q "bun ran" "$WORK/stop.log"
assert_contains "stop requested" "$(cat "$WORK/stop.out")" "the stop is reported"

cat > "$WORK/cfg/easyutils/mnn.toml" << TOML
schema = 1

[notify]
backend = "notify-send"
app_name = "mytest"
icon = "myicon"
expire_timeout_ms = 1234
TOML
NOTIFY_BACKEND='' bash "$MNN" -n notify test > "$WORK/notify.out" 2>&1
assert_eq 0 "$?" "notify.backend = notify-send is accepted"
assert_contains "notify-send --app-name=mytest --urgency=low --expire-time=1234 --icon=myicon" "$(cat "$WORK/notify.out")" "the notify settings in mnn.toml are applied"
NOTIFY_BACKEND=kdialog bash "$MNN" -n notify test > "$WORK/notify.out" 2>&1
assert_contains "kdialog --title" "$(cat "$WORK/notify.out")" "NOTIFY_BACKEND overrides notify.backend"

for key in on_start on_interactive; do
  printf 'schema = 1\n\n[notify]\n%s = true\n' "$key" > "$WORK/cfg/easyutils/mnn.toml"
  bash "$MNN" -n notify test > "$WORK/notify.out" 2>&1
  assert_eq 78 "$?" "the removed notify.$key key is refused"
  assert_contains "unknown setting 'notify.$key'" "$(cat "$WORK/notify.out")" "the refusal names notify.$key"
done

# A slot waits until the expected number run together, so slow machines do not lower the count.
shim slot "mkdir -p \"$WORK/running\"; : > \"$WORK/running/\$1\"; i=0; while [ \$(ls \"$WORK/running\" | wc -l) -lt \$(cat \"$WORK/want\") ] && [ \$i -lt 30 ]; do sleep 1; i=\$((i + 1)); done; ls \"$WORK/running\" | wc -l >> \"$WORK/counts\"; sleep 1; ls \"$WORK/running\" | wc -l >> \"$WORK/counts\"; rm -f \"$WORK/running/\$1\""
slots()
{
  printf 'schema = 1\n%s' "$1"
  for i in 1 2 3 4 5 6; do
    printf '[[mnn.custom]]\nname = "slot%s"\ndetect = "slot"\ncommand = ["slot", "%s"]\n' "$i" "$i"
  done
}
peak()
{
  printf '%s\n' "$1" > "$WORK/want"
  shift
  rm -f -- "$WORK/counts"
  bash "$MNN" --disable-log --config "$WORK/jobs.toml" -P "$@" slot1 slot2 slot3 slot4 slot5 slot6 < /dev/null > "$WORK/jobs.out" 2>&1 || return
  sort -n "$WORK/counts" | tail -1 | tr -d ' '
}
slots '' > "$WORK/jobs.toml"
assert_eq 6 "$(peak 6)" "without mnn.jobs a parallel run starts every target at once"
slots $'[mnn]\njobs = 4\n' > "$WORK/jobs.toml"
assert_eq 4 "$(peak 4)" "mnn.jobs = 4 runs at most 4 targets at once"
assert_eq 2 "$(peak 2 -j 2)" "-j wins over mnn.jobs"
assert_eq 6 "$(peak 6 -j 0)" "-j 0 lifts the limit set by mnn.jobs"
bash "$MNN" --disable-log -P -j abc slot1 < /dev/null > "$WORK/jobs.out" 2>&1
assert_eq 2 "$?" "-j with a non-number is a usage error"
bash "$MNN" --disable-log -P -j -1 slot1 < /dev/null > "$WORK/jobs.out" 2>&1
assert_eq 2 "$?" "-j with a negative number is a usage error"
slots $'[mnn]\njobs = -1\n' > "$WORK/jobs.toml"
bash "$MNN" --disable-log --config "$WORK/jobs.toml" -P slot1 < /dev/null > "$WORK/jobs.out" 2>&1
assert_eq 78 "$?" "a negative mnn.jobs is a configuration error"

test_finish
