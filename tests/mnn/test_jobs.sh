#!/usr/bin/env bash
set -uo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)
# shellcheck source=../lib/assert.sh
source -- "$ROOT/tests/lib/assert.sh"
source -- "$ROOT/lib/std/core.sh"
std::core::import mnn/schedule
MNN=$ROOT/bin/mnn

WORK=$(mktemp -d "${TMPDIR:-/tmp}/mnnjobs.XXXXXX")
trap 'rm -rf -- "$WORK"' EXIT
export HOME=$WORK/home XDG_CONFIG_HOME=$WORK/cfg XDG_DATA_HOME=$WORK/data XDG_STATE_HOME=$WORK/state
mkdir -p -- "$HOME" "$WORK/bin" "$WORK/cfg/easyutils"
export PATH=$WORK/bin:$PATH
export NOTIFY_BACKEND=dbus

printf '#!/bin/sh\ncase "$*" in\n  *list*) echo "snapshot-marker"; exit 0 ;;\n  *--dry-run*) exit 0 ;;\nesac\necho "uv $*" >> "%s/calls.log"\n' "$WORK" > "$WORK/bin/uv"
chmod 755 "$WORK/bin/uv"
printf '#!/bin/sh\necho "$*" >> "%s/systemctl.calls"\ncase "$*" in *"is-active --quiet mnn.service") exit 0 ;; esac\nexit 0\n' "$WORK" > "$WORK/bin/systemctl"
chmod 755 "$WORK/bin/systemctl"

git init -q --bare "$WORK/remote.git"
git clone -q "$WORK/remote.git" "$WORK/work" 2> /dev/null
(cd "$WORK/work" && git config user.email t@t && git config user.name t && echo a > f && git add f && git commit -qm one && git push -q origin HEAD:main) 2> /dev/null
git -C "$WORK/remote.git" symbolic-ref HEAD refs/heads/main
(cd "$WORK/work" && git fetch -q origin && git branch -q --set-upstream-to=origin/main "$(git rev-parse --abbrev-ref HEAD)") 2> /dev/null
git clone -q "$WORK/remote.git" "$WORK/other" 2> /dev/null
(cd "$WORK/other" && git config user.email t@t && git config user.name t && echo b > g && git add g && git commit -qm two && git push -q origin HEAD:main) 2> /dev/null
(cd "$WORK/work" && git fetch -q origin)

cat > "$WORK/cfg/easyutils/mnn.toml" << TOML
schema = 1

[schedule]
enable = true
randomized_delay_sec = "10min"

[[job]]
name = "updates"
kind = "mnn"
targets = ["uv"]
dates = "Mon,Thu 03:00"

[[job]]
name = "repo"
kind = "vcs"
vcs = "git"
path = "$WORK/work"
operation = "pull"
dates = "hourly"

[[job]]
name = "photos"
kind = "rsync"
source = "$WORK/src/"
destination = "$WORK/dst/"
dates = "weekly"

[[job]]
name = "photos2"
kind = "rsync"
source = "$WORK/src/"
destination = "$WORK/dst2/"
args = ["--exclude=tmp"]
delete = true
dates = "*-*-15 04:30"
TOML

cp "$WORK/cfg/easyutils/mnn.toml" "$WORK/valid.toml"
run()
{
  bash "$MNN" "$@" < /dev/null > "$WORK/out" 2>&1
}

run schedule render --backend cron
assert_eq 0 "$?" "cron render succeeds"
assert_contains "0 3 * * 1,4" "$(cat "$WORK/out")" "cron fields for Mon,Thu 03:00"
assert_contains "# mnn:updates" "$(cat "$WORK/out")" "cron line is tagged for removal"
assert_contains "30 4 15 * *" "$(cat "$WORK/out")" "monthly-at translates to cron"

run schedule render --backend systemd
assert_eq 0 "$?" "systemd render succeeds"
assert_contains "### mnn.service" "$(cat "$WORK/out")" "systemd uses one MNN service"
assert_contains "Type=simple" "$(cat "$WORK/out")" "systemd service runs the combined scheduler"
assert_contains "--scheduler-all" "$(cat "$WORK/out")" "systemd service schedules all enabled jobs"
assert_false "systemd no longer renders per-job units" grep -q "mnn-updates\\|mnn-repo" "$WORK/out"
assert_contains "ExecStart=" "$(cat "$WORK/out")" "service has ExecStart"
if command -v systemd-analyze > /dev/null 2>&1; then
  mkdir -p "$WORK/units"
  awk -v d="$WORK/units" '/^### /{f=d "/" $2; next} f{print > f}' "$WORK/out"
  (cd "$WORK/units" && systemd-analyze verify mnn.service > "$WORK/verify.out" 2>&1)
  assert_eq 0 "$?" "systemd-analyze accepts the rendered MNN service"
fi
year_now=$(date +%Y)
mnn::schedule::next_due yearly "$(date +%s)" 0 0 0 ""
assert_eq "$(date -d "$((year_now + 1))-01-01 00:00:00" +%s)" "$_SCH_NEXT" "yearly jobs resolve to next January"

cat "$WORK/valid.toml" > "$WORK/cfg/easyutils/mnn.toml"
sed -i 's/^enable = true$/enable = true\nbackend = "systemd"\nlevel = "system"/' "$WORK/cfg/easyutils/mnn.toml"
run schedule render
assert_contains "# MNN scheduler (systemd, system)" "$(cat "$WORK/out")" "schedule.backend and schedule.level come from the config"
run schedule render --backend cron
assert_contains "# mnn:updates" "$(cat "$WORK/out")" "--backend wins over schedule.backend"
cp "$WORK/valid.toml" "$WORK/cfg/easyutils/mnn.toml"

run schedule render --backend launchd
assert_eq 0 "$?" "launchd render succeeds"
assert_contains "<string>--scheduler</string>" "$(cat "$WORK/out")" "launchd runs the scheduler loop"
if command -v xmllint > /dev/null 2>&1; then
  awk '/<\?xml/{n++} n==1{print} /<\/plist>/{if (n==1) exit}' "$WORK/out" > "$WORK/updates.plist"
  xmllint --noout "$WORK/updates.plist"
  assert_eq 0 "$?" "launchd plist is well-formed XML"
fi

run schedule render --backend openrc
assert_eq 0 "$?" "openrc render succeeds"
assert_contains "#!/sbin/openrc-run" "$(cat "$WORK/out")" "openrc script header"
sh -n "$WORK/out"
assert_eq 0 "$?" "openrc script is valid sh"

run schedule render --backend sysvinit
assert_eq 0 "$?" "sysvinit render succeeds"
assert_contains "### BEGIN INIT INFO" "$(cat "$WORK/out")" "sysvinit script has an LSB header"
assert_contains "start)" "$(cat "$WORK/out")" "sysvinit script handles start"
sh -n "$WORK/out"
assert_eq 0 "$?" "sysvinit script is valid sh"

run schedule install --backend cron -n
assert_eq 0 "$?" "cron install dry run succeeds"
assert_contains "# BEGIN mnn schedule" "$(cat "$WORK/out")" "dry run shows the managed block"
assert_false "dry run does not touch crontab" test -e "$WORK/crontab-touched"

run --run-job updates --disable-log
assert_eq 0 "$?" "mnn job runs its targets"
assert_eq "uv tool upgrade --all" "$(cat "$WORK/calls.log" 2> /dev/null)" "job calls the uv target"

run --run-job repo --disable-log
assert_eq 0 "$?" "vcs pull job succeeds"
assert_eq "$(git -C "$WORK/remote.git" rev-parse main)" "$(git -C "$WORK/work" rev-parse HEAD)" "vcs job fast-forwarded the clone"

echo dirty > "$WORK/work/untracked"
run --run-job repo --disable-log
assert_eq 0 "$?" "dirty worktree skips pull without failing"
assert_contains "not clean" "$(cat "$WORK/out")" "skip is reported"
rm -f -- "$WORK/work/untracked"

git clone -q "$WORK/remote.git" "$WORK/div" 2> /dev/null
(cd "$WORK/div" && echo local > local.txt && git add local.txt && git commit -qm local) 2> /dev/null
div_head=$(git -C "$WORK/div" rev-parse HEAD)
(cd "$WORK/other" && git pull -q --ff-only origin main && echo remote > remote.txt && git add remote.txt && git commit -qm remote && git push -q origin HEAD:main) 2> /dev/null
cat >> "$WORK/cfg/easyutils/mnn.toml" << TOML

[[job]]
name = "diverged"
kind = "vcs"
vcs = "git"
path = "$WORK/div"
operation = "pull"
dates = "hourly"
TOML
run --run-job diverged --disable-log
assert_eq 0 "$?" "diverged history skips pull without failing"
assert_contains "diverged" "$(cat "$WORK/out")" "diverged skip is reported"
assert_eq "$div_head" "$(git -C "$WORK/div" rev-parse HEAD)" "diverged history is left unchanged"

mkdir -p "$WORK/src" "$WORK/dst"
echo p > "$WORK/src/a.jpg"
run --run-job photos --disable-log
assert_eq 0 "$?" "rsync job copies files"
assert_true "file arrived" test -f "$WORK/dst/a.jpg"

echo gone > "$WORK/dst/stale.txt"
run --run-job photos2 --disable-log
assert_eq 0 "$?" "rsync job with delete succeeds"
assert_false "delete removes files absent from source" test -e "$WORK/dst2/stale.txt"

run --run-job missing
assert_eq 1 "$?" "unknown job is an error"

run notify test -n
assert_eq 0 "$?" "notify test dry run succeeds"
assert_contains "dbus" "$(cat "$WORK/out")dbus" "notify test plans a command"

printf 'schema = 1\n[[job]]\nname = "Bad Name"\nkind = "mnn"\n' > "$WORK/cfg/easyutils/mnn.toml"
run schedule render
assert_eq 1 "$?" "job name with uppercase is rejected"

cat > "$WORK/bin/cargo" << 'CARGO'
#!/bin/sh
if [ "$1" = install ] && [ "$2" = --list ]; then
  cat << LIST
ripgrep v14.1.0:
    rg
mytool v0.2.0 (/home/u/src/mytool):
    mytool
serde-tool v1.3.4:
    serde-tool
other v0.1.0 (https://example.com/o.git#abc123):
    other
LIST
  exit 0
fi
if [ "$1" = install-update ] && [ "$2" = -l ]; then
  exit 0
fi
echo "cargo $*" >> "$WORK_CALLS"
exit 0
CARGO
chmod 755 "$WORK/bin/cargo"
WORK_CALLS=$WORK/cargo.calls
export WORK_CALLS
sed -i "s|WORK_CALLS|$WORK_CALLS|" "$WORK/bin/cargo" 2> /dev/null || true
printf 'schema = 1\n' > "$WORK/cfg/easyutils/mnn.toml"
run -n cargo
assert_false "cargo does not rebuild every crate without cargo-update" grep -q "install --locked" "$WORK/out"
if command -v cargo-install-update > /dev/null 2>&1; then
  assert_contains "install-update -a" "$(cat "$WORK/out")" "cargo updater is used when installed"
else
  assert_contains "cargo-install-update is not installed" "$(cat "$WORK/out")" "cargo target explains why it is skipped"
fi
printf '#!/bin/sh\necho "cargo-install-update $*"\n' > "$WORK/bin/cargo-install-update"
chmod 755 "$WORK/bin/cargo-install-update"
run -n cargo
assert_contains "install-update -a" "$(cat "$WORK/out")" "with cargo-update, cargo plans one incremental update"

cp "$WORK/valid.toml" "$WORK/cfg/easyutils/mnn.toml"
run schedule render --backend schtasks
assert_contains "schtasks /Create" "$(cat "$WORK/out")" "schtasks command is rendered"
assert_contains "/SC WEEKLY /D MON,THU /ST 03:00" "$(cat "$WORK/out")" "weekly schtasks trigger"

run schedule install --backend runit -n
assert_eq 0 "$?" "runit user install dry run succeeds"
assert_false "runit dry run writes nothing" test -e "$XDG_CONFIG_HOME/sv/mnn-updates/run"
run schedule install --backend runit
assert_eq 0 "$?" "runit user install succeeds"
assert_true "runit run script written" test -x "$XDG_CONFIG_HOME/sv/mnn-updates/run"
assert_contains "--scheduler" "$(cat "$XDG_CONFIG_HOME/sv/mnn-updates/run")" "runit script runs the scheduler loop"
assert_true "runit service linked" test -L "$XDG_CONFIG_HOME/service/mnn-updates"
run schedule remove --backend runit
assert_false "runit remove unlinks the service" test -L "$XDG_CONFIG_HOME/service/mnn-updates"

mkdir -p "$XDG_CONFIG_HOME/systemd/user"
touch "$XDG_CONFIG_HOME/systemd/user/mnn-updates.service" "$XDG_CONFIG_HOME/systemd/user/mnn-updates.timer"
run schedule install --backend systemd -n
assert_eq 0 "$?" "systemd user install dry run succeeds"
assert_contains "$XDG_CONFIG_HOME/systemd/user/mnn.service" "$(cat "$WORK/out")" "dry run writes the unified service"
assert_false "systemd dry run does not write the service" test -e "$XDG_CONFIG_HOME/systemd/user/mnn.service"
assert_true "systemd dry run leaves legacy units alone" test -f "$XDG_CONFIG_HOME/systemd/user/mnn-updates.timer"
run schedule install --backend systemd
assert_eq 0 "$?" "systemd user install succeeds"
assert_true "systemd writes one mnn.service" test -f "$XDG_CONFIG_HOME/systemd/user/mnn.service"
assert_false "systemd removes legacy per-job units" test -e "$XDG_CONFIG_HOME/systemd/user/mnn-updates.service"
assert_false "systemd removes legacy per-job timers" test -e "$XDG_CONFIG_HOME/systemd/user/mnn-updates.timer"
assert_contains "restart mnn.service" "$(cat "$WORK/systemctl.calls")" "systemd reloads the unified service"
assert_contains "disable --now mnn-updates.timer" "$(cat "$WORK/systemctl.calls")" "systemd disables the legacy timer"
assert_contains "stop mnn-updates.service" "$(cat "$WORK/systemctl.calls")" "systemd stops a legacy service"
run schedule remove --backend systemd
assert_eq 0 "$?" "systemd user service removal succeeds"
assert_false "systemd remove deletes mnn.service" test -e "$XDG_CONFIG_HOME/systemd/user/mnn.service"

run schedule install --backend dinit
assert_eq 0 "$?" "dinit user install succeeds"
assert_contains "command = " "$(cat "$XDG_CONFIG_HOME/dinit.d/mnn-updates")" "dinit service has a command"
assert_contains "type = process" "$(cat "$XDG_CONFIG_HOME/dinit.d/mnn-updates")" "dinit service is a process"

mkdir -p "$WORK/stage"
cp "$WORK/valid.toml" "$WORK/cfg/easyutils/mnn.toml"
run schedule install --level system --backend systemd --root "$WORK/stage"
assert_eq 0 "$?" "system-level systemd units can be staged under --root"
assert_contains "User=" "$(cat "$WORK/stage/etc/systemd/system/mnn.service")" "staged service runs as a named user"
if command -v systemd-analyze > /dev/null 2>&1; then
  (cd "$WORK/stage/etc/systemd/system" && systemd-analyze verify mnn.service > "$WORK/verify2.out" 2>&1)
  assert_eq 0 "$?" "staged system units pass systemd-analyze verify"
fi
run schedule install --level system --backend openrc --root "$WORK/stage"
assert_true "staged openrc script is executable" test -x "$WORK/stage/etc/init.d/mnn-updates"
run schedule install --level system --backend systemd
assert_contains "need root" "$(cat "$WORK/out")" "without --root, system units are not written"

printf '#!/bin/sh\necho "flatpak $*" >> "%s/calls.log"\n' "$WORK" > "$WORK/bin/flatpak"
chmod 755 "$WORK/bin/flatpak"
run -n flatpak
assert_contains "flatpak update --user" "$(cat "$WORK/out")" "user flatpak step is limited to the user installation"
rm -rf -- "$WORK/state"
run --run-job updates -n --disable-log
assert_false "run-job dry run writes no job state" test -e "$XDG_STATE_HOME/easyutils/mnn/jobs/updates.state"
run --run-job updates --disable-log
assert_contains "Summary:" "$(cat "$WORK/out")" "run-job prints a summary line"
assert_true "run-job writes its state after a real run" test -e "$XDG_STATE_HOME/easyutils/mnn/jobs/updates.state"
run schedule render --backend systemd --level user
assert_contains "Environment=\"PATH=" "$(cat "$WORK/out")" "service units carry an explicit PATH"
assert_contains "$WORK/bin" "$(cat "$WORK/out")" "service PATH includes the user's command directories"

cat > "$WORK/scheduler-all-test.sh" << 'BASH'
source "$ROOT/lib/std/core.sh"; std::core::import mnn/jobs
JOB_NAMES=(first second disabled)
declare -A JOB_INDEX=([first]=0 [second]=1 [disabled]=2)
MNN_STOP=0
std::config::get() { return 1; }
std::log::info() { :; }
std::log::warn() { :; }
std::lock::try() { return 0; }
std::lock::release() { return 0; }
mnn::jobs::job_get() {
  if [[ $2 == enabled ]]; then
    [[ $1 != disabled ]] && _MJ_VAL=true || _MJ_VAL=false
  fi
}
mnn::jobs::job_next_due() { _MJ_NEXT_DUE=$(($2 + 1)); }
mnn::jobs::read_state() { _MJ_LAST_RUN=0; }
count=0
mnn::jobs::run_job() {
  printf '%s\n' "$1" >> "$OUT"
  count=$((count + 1))
  ((count == 2)) && MNN_STOP=1
}
mnn::jobs::scheduler_all
[[ $? == 130 ]]
[[ $(sort "$OUT") == $'first\nsecond' ]]
BASH
ROOT=$ROOT OUT="$WORK/scheduler-runs" bash "$WORK/scheduler-all-test.sh"
assert_eq 0 "$?" "unified scheduler runs all enabled jobs and stops cleanly"

cat > "$WORK/cfg/easyutils/mnn.toml" << TOML
schema = 1

[[job]]
name = "idle"
kind = "mnn"
targets = ["uv"]
dates = "yearly"
TOML
bash "$MNN" --scheduler-all --disable-log > "$WORK/scheduler.out" 2>&1 &
scheduler_pid=$!
sleep 1
assert_true "unified scheduler remains running while idle" kill -0 "$scheduler_pid"
calls_before=$(wc -l < "$WORK/calls.log")
run --disable-log uv
assert_eq 0 "$?" "manual update runs while the unified scheduler is idle"
assert_eq "$((calls_before + 1))" "$(wc -l < "$WORK/calls.log")" "manual update executes while scheduler is alive"
kill -TERM "$scheduler_pid"
wait "$scheduler_pid"
assert_eq 130 "$?" "unified scheduler stops after SIGTERM"

printf '#!/bin/sh\necho "brew $*" >> "%s/calls.log"\n' "$WORK" > "$WORK/bin/brew"
chmod 755 "$WORK/bin/brew"
printf 'schema = 1\n[[job]]\nname = "brewjob"\nkind = "mnn"\ntargets = ["brew"]\ndates = "daily"\n' > "$WORK/cfg/easyutils/mnn.toml"
run --run-job brewjob -n --disable-log
assert_eq 0 "$?" "a job with an environment-prefixed step does not crash"
cp "$WORK/valid.toml" "$WORK/cfg/easyutils/mnn.toml"
assert_contains "HOMEBREW_NO_AUTO_UPDATE" "$(cat "$WORK/out")" "brew step runs through env in scheduled mode"

test_finish
