#!/usr/bin/env bash
set -uo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)
# shellcheck source=../lib/assert.sh
source -- "$ROOT/tests/lib/assert.sh"
MNN=$ROOT/bin/mnn

WORK=$(mktemp -d "${TMPDIR:-/tmp}/mnntest.XXXXXX")
trap 'rm -rf -- "$WORK"' EXIT
export HOME=$WORK/home XDG_CONFIG_HOME=$WORK/cfg XDG_DATA_HOME=$WORK/data XDG_STATE_HOME=$WORK/state
mkdir -p -- "$HOME" "$WORK/bin"
export PATH=$WORK/bin:$PATH

shim()
{
  local name=$1 code=${2:-0}
  # shellcheck disable=SC2016
  printf '#!/bin/sh\ncase "$*" in\n  *list*|*"ls -g"*) echo "snapshot-marker $1"; exit 0 ;;\n  *--dry-run*) exit 0 ;;\nesac\necho "%s $*" >> "%s/calls.log"\nexit %s\n' "$name" "$WORK" "$code" > "$WORK/bin/$name"
  chmod 755 "$WORK/bin/$name"
}

run_mnn()
{
  bash "$MNN" "$@" < /dev/null > "$WORK/out" 2>&1
}

run_mnn_tty()
{
  python3 - "$MNN" "$WORK/tty.out" "$@" << 'PY'
import os
import pty
import subprocess
import sys

master, slave = pty.openpty()
env = os.environ.copy()
env["NO_COLOR"] = "1"
process = subprocess.Popen(
    ["bash", sys.argv[1], *sys.argv[3:]],
    stdin=slave,
    stdout=slave,
    stderr=slave,
    env=env,
)
os.close(slave)
output = bytearray()
while True:
    try:
        chunk = os.read(master, 4096)
    except OSError:
        break
    if not chunk:
        break
    output.extend(chunk)
os.close(master)
with open(sys.argv[2], "wb") as stream:
    stream.write(output)
sys.exit(process.wait())
PY
}

shim uv
shim bun
shim rustup 3

run_mnn --help
assert_eq 0 "$?" "help exits 0"

run_mnn --bogus-flag
assert_eq 2 "$?" "unknown option exits 2"

run_mnn nosuchtarget
assert_eq 2 "$?" "unknown target exits 2"

printf 'schema = 1\n[mnn]\ntargets = [\n' > "$WORK/bad.toml"
run_mnn --config "$WORK/bad.toml" --list-targets
assert_eq 78 "$?" "broken config exits 78"
assert_contains "expected" "$(cat "$WORK/out")" "config error is reported"

printf 'schema = 1\n[mnn]\nelevate = "always"\n' > "$WORK/bad2.toml"
run_mnn --config "$WORK/bad2.toml" --list-targets
assert_eq 78 "$?" "invalid enum value exits 78"

run_mnn -n uv bun
assert_eq 0 "$?" "dry run succeeds"
assert_contains "[dry-run] uv" "$(cat "$WORK/out")" "dry run prints the uv step"
assert_false "dry run executes nothing" test -e "$WORK/calls.log"
assert_false "dry run creates no state directory" test -e "$XDG_STATE_HOME/easyutils/mnn"

run_mnn -V
assert_eq 0 "$?" "--version succeeds"
assert_eq "mnn (easyutils) $EU_VERSION" "$(cat "$WORK/out")" "--version prints the suite version"

run_mnn --disable-log uv bun
assert_eq 0 "$?" "real run with logging disabled succeeds"
assert_eq "uv tool upgrade --all" "$(sed -n 1p "$WORK/calls.log")" "uv step runs with the expected argv"
assert_eq "bun upgrade" "$(sed -n 2p "$WORK/calls.log")" "bun step runs with the expected argv"
assert_eq 0 "$(find "$XDG_STATE_HOME/easyutils/mnn" -name 'mnn-*.log' 2> /dev/null | wc -l)" "disabled log writes no log file"
snap_uv=$(find "$XDG_STATE_HOME/easyutils/mnn/snapshots" -name uv.txt 2> /dev/null | head -1)
assert_true "a real run records the uv snapshot" test -n "$snap_uv"

assert_false "no mnn.toml exists yet" test -e "$XDG_CONFIG_HOME/easyutils/mnn.toml"
MNN_CFG_CORE_LOG=false run_mnn uv
assert_eq 0 "$?" "a run with MNN_CFG_CORE_LOG and no config file succeeds"
assert_eq 0 "$(find "$XDG_STATE_HOME/easyutils/mnn" -name 'mnn-*.log' 2> /dev/null | wc -l)" "MNN_CFG_* applies without a config file"

printf 'schema = 1\n[mnn.target.uv]\nargs = ["--extra", "two words"]\n' > "$WORK/args.toml"
rm -f -- "$WORK/calls.log"
run_mnn --disable-log --config "$WORK/args.toml" uv
assert_eq 0 "$?" "a run with target args succeeds"
assert_eq "uv tool upgrade --all --extra two words" "$(cat "$WORK/calls.log")" "mnn.target.NAME.args is appended to the target's command"
assert_contains "snapshot-marker" "$(cat "$snap_uv" 2> /dev/null)" "the snapshot holds the list output"
assert_eq 0 "$(find "$XDG_STATE_HOME/easyutils/mnn/snapshots" -name '*.tmp' 2> /dev/null | wc -l)" "no temporary snapshot file is left behind"
assert_eq "snapshot-marker tool" "$(cat "$snap_uv")" "snapshot content is the list output, not the step"
mkdir -p "$XDG_STATE_HOME/easyutils/mnn/snapshots"
for i in $(seq 1 25); do
  mkdir -p "$(printf '%s/easyutils/mnn/snapshots/20200101%06d-1' "$XDG_STATE_HOME" "$i")"
done
run_mnn --disable-log uv
assert_eq 20 "$(find "$XDG_STATE_HOME/easyutils/mnn/snapshots" -mindepth 1 -maxdepth 1 -type d | wc -l)" "snapshots keep only the 20 most recent runs"
assert_false "the oldest snapshot directory is removed" test -d "$XDG_STATE_HOME/easyutils/mnn/snapshots/20200101000001-1"
assert_true "the newest old snapshot is kept" test -d "$XDG_STATE_HOME/easyutils/mnn/snapshots/20200101000025-1"

run_mnn --disable-log uv rustup
assert_eq 1 "$?" "a failing target makes the run exit 1"
assert_contains "1 failed (rustup)" "$(cat "$WORK/out")" "failing target is named in the summary"

run_mnn --disable-log --list-targets
assert_eq 0 "$?" "list-targets succeeds"
assert_contains "uv" "$(cat "$WORK/out")" "list-targets names uv"

run_mnn --gen-config
assert_eq 0 "$?" "gen-config writes a default config"
assert_true "gen-config writes the file" test -f "$XDG_CONFIG_HOME/easyutils/mnn.toml"
run_mnn --gen-config
assert_eq 1 "$?" "gen-config refuses to overwrite"
assert_contains "not overwriting" "$(cat "$WORK/out")" "overwrite refusal is explained"

rm -f -- "$WORK/calls.log"
printf 'schema = 1\n[mnn]\ntargets = ["uv", "bun"]\n' > "$WORK/t.toml"
run_mnn --config "$WORK/t.toml" -n
assert_contains "[dry-run] uv" "$(cat "$WORK/out")" "config targets are used when none are given"
assert_contains "[dry-run] bun" "$(cat "$WORK/out")" "every configured target is planned"

rm -f -- "$WORK/calls.log"
printf 'schema = 1\n[mnn.target.uv]\nenabled = false\n' > "$WORK/off.toml"
run_mnn --config "$WORK/off.toml" --disable-log uv bun
assert_contains "disabled in config" "$(cat "$WORK/out")" "disabled target is reported and skipped"
assert_eq "bun upgrade" "$(cat "$WORK/calls.log")" "only enabled targets run"

run_mnn --disable-log -n --parallel uv bun
assert_eq 0 "$?" "parallel dry run succeeds"

bash -c '
  source "'"$ROOT"'/lib/std/core.sh"; std::core::import term log cli fs proc lock xdg
  source "'"$ROOT"'/lib/std/core.sh"; std::core::import toml
  source "'"$ROOT"'/lib/std/core.sh"; std::core::import mnn/targets
  mnn::targets::register_all
  MNN_HOST_OS=freebsd
  mnn::targets::os_matches pkg_freebsd && echo yes-freebsd
  mnn::targets::os_matches pkg_termux || echo no-termux
  MNN_HOST_OS=termux
  mnn::targets::os_matches pkg_termux && echo yes-termux
  MNN_HOST_OS=linux
  mnn::targets::os_matches port || echo no-port
' > "$WORK/os.out" 2>&1
assert_contains "yes-freebsd" "$(cat "$WORK/os.out")" "FreeBSD matches the freebsd pkg target"
assert_contains "no-termux" "$(cat "$WORK/os.out")" "Linux does not match the Termux target"
assert_contains "yes-termux" "$(cat "$WORK/os.out")" "Termux matches its own target"
assert_contains "no-port" "$(cat "$WORK/os.out")" "Linux does not match MacPorts"

bash -c '
  source "'"$ROOT"'/lib/std/core.sh"; std::core::import term log cli fs proc lock xdg
  source "'"$ROOT"'/lib/std/core.sh"; std::core::import toml
  source "'"$ROOT"'/lib/std/core.sh"; std::core::import mnn/targets
  mnn::targets::available() { [[ $1 == dnf ]]; }
  mnn::targets::register_all
  printf "dnf=%s yum=%s\n" "${MNN_DETECT[dnf]}" "${MNN_DETECT[yum]}"
' > "$WORK/rpm-dnf.out" 2>&1
assert_contains "dnf=dnf yum=" "$(cat "$WORK/rpm-dnf.out")" "DNF suppresses Yum when both are available"
bash -c '
  source "'"$ROOT"'/lib/std/core.sh"; std::core::import term log cli fs proc lock xdg
  source "'"$ROOT"'/lib/std/core.sh"; std::core::import toml
  source "'"$ROOT"'/lib/std/core.sh"; std::core::import mnn/targets
  mnn::targets::available() { return 1; }
  mnn::targets::register_all
  printf "yum=%s\n" "${MNN_DETECT[yum]}"
' > "$WORK/rpm-yum.out" 2>&1
assert_contains "yum=yum" "$(cat "$WORK/rpm-yum.out")" "Yum remains the fallback when DNF is unavailable"

bash -c '
  source "'"$ROOT"'/lib/std/core.sh"; std::core::import term log cli fs proc lock xdg
  source "'"$ROOT"'/lib/std/core.sh"; std::core::import toml
  source "'"$ROOT"'/lib/std/core.sh"; std::core::import mnn/targets
  mnn::targets::register_all
  MNN_STEPS=()
  MNN_STEP_SCOPE=()
  mnn::targets::steps_flatpak
  printf "target=%s steps=%s scopes=%s,%s\n" \
    "${MNN_SCOPE[flatpak]}" "${#MNN_STEPS[@]}" \
    "${MNN_STEP_SCOPE[0]}" "${MNN_STEP_SCOPE[1]}"
' > "$WORK/flatpak-steps.out" 2>&1
assert_contains "target=user steps=2 scopes=user,sudo" "$(cat "$WORK/flatpak-steps.out")" "Flatpak has one parent with user and system children"
assert_false "there is no separate system Flatpak target" grep -q 'flatpak_system' "$WORK/flatpak-steps.out"

mkdir -p "$WORK/trusted/usr/sbin" "$WORK/trusted/usr/bin"
cat > "$WORK/trusted/usr/sbin/sudo" << 'EOF'
#!/bin/sh
if [ "${1:-}" = -n ]; then shift; fi
exec "$@"
EOF
chmod 755 "$WORK/trusted/usr/sbin/sudo"
ln -s ../sbin/sudo "$WORK/trusted/usr/bin/sudo"
printf '#!/bin/sh\nexit 0\n' > "$WORK/trusted/usr/sbin/dnf"
chmod 755 "$WORK/trusted/usr/sbin/dnf"
bash -c '
  work=$1
  source "$2/lib/std/core.sh"; std::core::import term log cli fs proc lock xdg
  source "$2/lib/std/core.sh"; std::core::import toml
  source "$2/lib/std/core.sh"; std::core::import mnn/targets
  _mnn_targets_trusted_dirs() { _MNN_DIRS=("$work/trusted/usr/sbin" "$work/trusted/usr/bin"); }
  _mnn_targets_owner_ok() { [[ -f $1 && -x $1 ]]; }
  mnn::targets::find_elevator mnn || exit 1
  elevator=$_MNN_RESOLVED
  MNN_SCOPE[dnf]=sudo
  timeout_cmd() { local secs=$1; shift; "$@"; }
  MNN_BACKGROUND=1
  mnn::targets::updates_available dnf sudo "$elevator" 5 > "$work/precheck.out" 2>&1
  check_status=$?
  printf "elevator=%s\nstatus=%s\n" "$elevator" "$check_status"
' _ "$WORK" "$ROOT" > "$WORK/elevator.out" 2>&1
assert_eq "$WORK/trusted/usr/sbin/sudo" "$(sed -n 's/^elevator=//p' "$WORK/elevator.out")" "elevator discovery uses the same trusted path resolver"
assert_contains "status=1" "$(cat "$WORK/elevator.out")" "a successful empty privileged check confirms no updates"
assert_false "a trusted sudo symlink does not produce a path warning" grep -q 'elevator path is not trusted' "$WORK/precheck.out"

cat > "$WORK/bin/npm" << 'EOF'
#!/bin/sh
case "$*" in
  "outdated --global --json")
    case ${NPM_CHECK_RESULT:-empty} in
      empty) printf '{}\n'; exit 0 ;;
      updates) printf '{"pkg":{"current":"1","wanted":"2"}}\n'; exit 1 ;;
      error) printf 'registry unavailable\n' >&2; exit 2 ;;
    esac
    ;;
  "ls -g --depth=0") exit 0 ;;
  "update -g") printf 'npm %s\n' "$*" >> "$CALLS_LOG" ;;
esac
exit 0
EOF
chmod 755 "$WORK/bin/npm"
rm -f -- "$WORK/calls.log"
export CALLS_LOG="$WORK/calls.log" NPM_CHECK_RESULT=empty
: > "$CALLS_LOG"
run_mnn --disable-log npm
assert_eq 0 "$?" "an empty native update check succeeds"
assert_contains "skipping Updating global npm packages (no updates available)" "$(cat "$WORK/out")" "a manager with no updates is skipped"
assert_false "an empty npm update check does not run npm update" grep -q '^npm update' "$WORK/calls.log"
if command -v python3 > /dev/null 2>&1; then
  run_mnn_tty --disable-log npm
  assert_eq 0 "$?" "TTY output reports a package with no updates"
  assert_contains "npm: Up to date" "$(cat "$WORK/tty.out")" "TTY output summarizes empty update checks"
  assert_contains "Summary: 1 succeeded, 0 failed" "$(cat "$WORK/tty.out")" "TTY summary uses readable result counts"
fi
NPM_CHECK_RESULT=updates
run_mnn --disable-log npm
assert_eq 0 "$?" "an update check with available packages proceeds"
assert_contains "npm update -g" "$(cat "$WORK/calls.log")" "an update check that reports packages runs the updater"
if command -v python3 > /dev/null 2>&1; then
  run_mnn_tty --disable-log npm
  assert_eq 0 "$?" "TTY output reports a successful update"
  assert_contains "npm: Updated (" "$(cat "$WORK/tty.out")" "TTY output summarizes successful updates"
fi
NPM_CHECK_RESULT=error
: > "$CALLS_LOG"
run_mnn --disable-log npm
assert_eq 0 "$?" "a failed update check still runs the updater"
assert_contains "npm update -g" "$(cat "$WORK/calls.log")" "a failed update check does not suppress updates"
unset CALLS_LOG NPM_CHECK_RESULT

export CALLS_LOG="$WORK/calls.log" RUSTUP_HAS_UPDATE=0
cat > "$WORK/bin/rustup" << 'EOF'
#!/bin/sh
case "$*" in
  check)
    if [ "${RUSTUP_HAS_UPDATE:-0}" = 1 ]; then
      printf 'stable - update available: 1.2.3 -> 1.2.4\n'
    else
      printf 'stable - up to date: 1.2.3\n'
    fi
    ;;
  update) printf 'rustup %s\n' "$*" >> "$CALLS_LOG" ;;
esac
exit 0
EOF
chmod 755 "$WORK/bin/rustup"
: > "$CALLS_LOG"
run_mnn --disable-log rustup
assert_eq 0 "$?" "rustup check recognizes lowercase no-update output"
assert_contains "skipping Updating Rust toolchains (no updates available)" "$(cat "$WORK/out")" "rustup skips when all toolchains are up to date"
assert_false "rustup does not update when check says up to date" grep -q '^rustup update' "$CALLS_LOG"
RUSTUP_HAS_UPDATE=1
run_mnn --disable-log rustup
assert_eq 0 "$?" "rustup check proceeds when an update is available"
assert_contains "rustup update" "$(cat "$CALLS_LOG")" "rustup update runs when its check finds an update"

export CARGO_HAS_UPDATE=0
cat > "$WORK/bin/cargo" << 'EOF'
#!/bin/sh
case "$*" in
  "install-update -l")
    printf 'Package Installed Latest Needs update\ncargo-update v1 v1 %s\n' "$([ "${CARGO_HAS_UPDATE:-0}" = 1 ] && printf Yes || printf No)"
    ;;
  "install-update -a"*) printf 'cargo %s\n' "$*" >> "$CALLS_LOG" ;;
esac
exit 0
EOF
chmod 755 "$WORK/bin/cargo"
shim cargo-install-update
: > "$CALLS_LOG"
run_mnn --disable-log cargo
assert_eq 0 "$?" "cargo check recognizes the installed-binaries table"
assert_contains "skipping Updating cargo-installed crates (no updates available)" "$(cat "$WORK/out")" "cargo skips when every installed binary is current"
assert_false "cargo does not update when every row says No" grep -q '^cargo install-update -a' "$CALLS_LOG"
CARGO_HAS_UPDATE=1
run_mnn --disable-log cargo
assert_eq 0 "$?" "cargo check proceeds when a table row needs updating"
assert_contains "cargo install-update -a" "$(cat "$CALLS_LOG")" "cargo updates when its table reports Yes"

export UV_HAS_UPDATE=0
cat > "$WORK/bin/uv" << 'EOF'
#!/bin/sh
case "$*" in
  "tool list --outdated")
    if [ "${UV_HAS_UPDATE:-0}" = 1 ]; then
      printf 'example-tool v1 [latest: v2]\n'
    fi
    ;;
  "tool list") printf 'snapshot-marker uv\n' ;;
  "tool upgrade --all") printf 'uv %s\n' "$*" >> "$CALLS_LOG" ;;
esac
exit 0
EOF
chmod 755 "$WORK/bin/uv"
: > "$CALLS_LOG"
run_mnn --disable-log uv
assert_eq 0 "$?" "uv uses its read-only outdated-tool listing"
assert_contains "skipping Upgrading uv tools (no updates available)" "$(cat "$WORK/out")" "uv skips when its outdated list is empty"
assert_false "uv does not upgrade when no tools are outdated" grep -q '^uv tool upgrade' "$CALLS_LOG"
UV_HAS_UPDATE=1
run_mnn --disable-log uv
assert_eq 0 "$?" "uv check proceeds when its outdated list has entries"
assert_contains "uv tool upgrade --all" "$(cat "$WORK/calls.log")" "uv upgrades when its outdated list is non-empty"

export PIPX_HAS_UPDATE=0
cat > "$WORK/bin/pipx" << 'EOF'
#!/bin/sh
case "$*" in
  "list --outdated --output json")
    if [ "${PIPX_HAS_UPDATE:-0}" = 1 ]; then
      printf '{\n  "status": "success",\n  "errors": [],\n  "packages": [{"name": "example"}]\n}\n'
    else
      printf '{\n  "status": "success",\n  "errors": [],\n  "packages": []\n}\n'
    fi
    ;;
  "list --short") printf 'snapshot-marker pipx\n' ;;
  upgrade-all) printf 'pipx %s\n' "$*" >> "$CALLS_LOG" ;;
esac
exit 0
EOF
chmod 755 "$WORK/bin/pipx"
: > "$CALLS_LOG"
run_mnn --disable-log pipx
assert_eq 0 "$?" "pipx parses its structured outdated-package list"
assert_contains "skipping Upgrading pipx packages (no updates available)" "$(cat "$WORK/out")" "pipx skips when its outdated package list is empty"
assert_false "pipx does not upgrade when no packages are outdated" grep -q '^pipx upgrade-all' "$CALLS_LOG"
PIPX_HAS_UPDATE=1
run_mnn --disable-log pipx
assert_eq 0 "$?" "pipx check proceeds when its outdated list has entries"
assert_contains "pipx upgrade-all" "$(cat "$WORK/calls.log")" "pipx upgrades when its outdated list is non-empty"
PIPX_HAS_UPDATE=0
: > "$CALLS_LOG"
run_mnn --disable-log --dry-run pipx
assert_eq 0 "$?" "pipx dry-run succeeds"
assert_false "pipx dry-run never runs the upgrading command" grep -q '^pipx upgrade-all' "$CALLS_LOG"
unset CALLS_LOG RUSTUP_HAS_UPDATE CARGO_HAS_UPDATE UV_HAS_UPDATE PIPX_HAS_UPDATE

shim pnpm
rm -f -- "$WORK/calls.log"
run_mnn --disable-log pnpm
assert_eq 0 "$?" "a manager with an empty update list succeeds"
assert_contains "no updates available" "$(cat "$WORK/out")" "an empty pnpm update check skips its update step"
assert_false "an empty pnpm update check does not run self-update" grep -q '^pnpm self-update' "$WORK/calls.log"

shim flatpak
rm -f -- "$WORK/calls.log"
run_mnn --disable-log flatpak
assert_eq 0 "$?" "the Flatpak parent skips unavailable system elevation"
assert_contains "targets: flatpak" "$(cat "$WORK/out")" "Flatpak is displayed as one parent target"
assert_contains "skipping Updating user flatpak packages (no updates available)" "$(cat "$WORK/out")" "the user child skips when it has no updates"
assert_eq "flatpak remote-ls --user --updates --columns=application" "$(cat "$WORK/calls.log")" "only the read-only user-scope check runs without elevation"
rm -f -- "$WORK/calls.log"
run_mnn --disable-log --parallel flatpak
assert_eq 0 "$?" "parallel Flatpak skips unavailable system elevation"
assert_contains "skipping system-scoped step" "$(cat "$WORK/out")" "parallel Flatpak never prompts for missing elevation"
assert_eq "flatpak remote-ls --user --updates --columns=application" "$(cat "$WORK/calls.log")" "parallel Flatpak runs only the user-scope precheck"

bash -c '
  work=$1
  eval "$(sed -n "/^_mnn_uses_sudo()$/,/^}$/p; /^_mnn_run_parallel()$/,/^}$/p" "$2/bin/mnn")"
  declare -A MNN_SCOPE=([u1]=user [u2]=user [u3]=user [s1]=sudo [s2]=sudo [s3]=sudo)
  SELECTED=(s1 u1 s2 u2 s3 u3) MNN_JOBS=0 MNN_STOP=0 MNN_STATE_DIR=$work/par-state SKIPPED_TARGETS=()
  _mnn_target_steps() { return 1; }
  _mnn_progress_set() { :; }
  _mnn_done_text() { _MNN_DONE_TEXT="$1 $2"; }
  _mnn_record() { printf "ran %s\n" "$1" >> "$work/par.log"; }
  _mnn_run_target()
  {
    if [[ ${MNN_SCOPE[$1]} == sudo ]]; then
      mkdir -p "$work/sudo.running"
      : > "$work/sudo.running/$1"
      local i=0
      while (($(ls "$work/sudo.running" | wc -l) < 3 && i < 100)); do
        sleep 0.3
        i=$((i + 1))
      done
      ls "$work/sudo.running" | wc -l >> "$work/sudo.counts"
      sleep 0.3
      rm -f "$work/sudo.running/$1"
    else
      sleep 0.3
    fi
  }
  _mnn_run_parallel
' _ "$WORK" "$ROOT" > "$WORK/par.out" 2>&1
assert_eq 6 "$(grep -c '^ran ' "$WORK/par.log")" "a parallel run finishes every target"
assert_eq 3 "$(sort -n "$WORK/sudo.counts" | tail -1 | tr -d ' ')" "a parallel run starts targets that need sudo together"

printf 'targets = ["uv"]\nverbose = true\nparallel = false\ndisable-log = true\n' > "$WORK/legacy.toml"
run_mnn --config "$WORK/legacy.toml" --list-targets
assert_eq 0 "$?" "legacy top-level config keys still load"
assert_contains "deprecated" "$(cat "$WORK/out")" "legacy keys produce deprecation warnings"

XDG_STATE_HOME=$WORK/empty-state run_mnn rollback
assert_eq 0 "$?" "rollback without snapshots succeeds"
assert_contains "no snapshots recorded yet" "$(cat "$WORK/out")" "rollback without snapshots says so"
out=$(cat "$WORK/out")
assert_eq "$out" "${out//snapshot \*/}" "rollback without snapshots prints no literal glob"

rb="$XDG_STATE_HOME/easyutils/mnn/snapshots/20261113-140000-111"
mkdir -p "$rb"
printf '/x/lib\n├── typescript@5.0.0\n└── @scope/tool@2.0.0\n├── evil;rm@1.0\n' > "$rb/npm.txt"
printf 'ruff v0.1.0\n' > "$rb/uv.txt"
printf 'brew 1.0\n' > "$rb/brew.txt"
printf '#!/bin/sh\necho "/x/lib"; echo "├── typescript@5.4.0"; echo "└── @scope/tool@2.0.0"\n' > "$WORK/bin/npm"
printf '#!/bin/sh\necho "ruff v0.4.0"\n' > "$WORK/bin/uv"
chmod 755 "$WORK/bin/npm" "$WORK/bin/uv"
run_mnn rollback 20261113-140000-111
assert_eq 0 "$?" "rollback succeeds"
assert_contains "npm install -g typescript@5.0.0" "$(cat "$WORK/out")" "a changed npm package gets a pin command"
assert_contains "uv tool install ruff==0.1.0" "$(cat "$WORK/out")" "a changed uv tool gets a pin command"
assert_false "an unchanged package gets no command" grep -q '@scope/tool' "$WORK/out"
assert_contains "not pinned" "$(cat "$WORK/out")" "a name with shell characters is never printed as a command"
assert_contains "no pin command for this target" "$(cat "$WORK/out")" "brew is reported as manual"
run_mnn rollback 'bad;name'
assert_eq 2 "$?" "a malformed run name is a usage error"
run_mnn rollback 20990101-000000-1
assert_eq 2 "$?" "an unknown run name is a usage error"

pn="$XDG_STATE_HOME/easyutils/mnn/snapshots/20261113-155000-1"
mkdir -p "$pn"
printf 'Legend: production dependency, optional only, dev only\n\n/home/x/pnpm/global/v11 (PRIVATE)\n\n  dependencies:\n├── @ibm/bob@2.0.1\n└── pnpm@12.18.0\n' > "$pn/pnpm.txt"
run_mnn rollback 20261113-155000-1
assert_contains "pnpm add -g @ibm/bob@2.0.1" "$(cat "$WORK/out")" "a pnpm package gets a pin command from the real listing format"
assert_false "pnpm legend lines are not read as packages" grep -q 'Legend' "$WORK/out"
printf 'pycowsay 0.0.0.2\n' > "$pn/pipx.txt"
run_mnn rollback 20261113-155000-1
assert_contains "pipx install pycowsay==0.0.0.2" "$(cat "$WORK/out")" "a pipx package gets a pin command from the real short-list format"

printf '#!/bin/sh\necho "uv-step-output-line"\n' > "$WORK/bin/uv"
chmod 755 "$WORK/bin/uv"
run_mnn --verbose --disable-log uv
assert_contains "uv-step-output-line" "$(cat "$WORK/out")" "verbose shows the package manager's own output"
run_mnn --quiet --disable-log uv
assert_false "quiet hides the package manager's output" grep -q 'uv-step-output-line' "$WORK/out"
assert_contains "Summary:" "$(cat "$WORK/out")" "quiet still prints the final summary"
assert_false "quiet prints no progress lines" grep -q 'running:' "$WORK/out"
run_mnn --disable-log uv
assert_false "a run without a terminal prints no progress spinner" grep -q 'running:' "$WORK/out"
if command -v python3 > /dev/null 2>&1; then
  printf '#!/bin/sh\nexit 1\n' > "$WORK/bin/bun"
  chmod 755 "$WORK/bin/bun"
  run_mnn_tty --disable-log bun
  assert_eq 1 "$?" "TTY output preserves a failed update"
  assert_contains "bun: Failed" "$(cat "$WORK/tty.out")" "TTY failure row identifies the target"
  assert_contains "Upgrading bun (exit 1)" "$(cat "$WORK/tty.out")" "TTY failure row keeps the useful error"
  assert_false "TTY failure row omits successful precheck chatter" grep -q "no reliable native update check" "$WORK/tty.out"
  assert_contains "Summary: 0 succeeded, 1 failed (bun)" "$(cat "$WORK/tty.out")" "TTY summary names failed targets"
fi

run_mnn --gen-config
assert_contains 'timeout = "2h"' "$(cat "$XDG_CONFIG_HOME/easyutils/mnn.toml")" "the default config limits each step to 2 hours"
printf '#!/bin/sh\ncase "$*" in\n  "tool list --outdated") echo "tool v1 [latest: v2]"; exit 0 ;;\n  "tool list") exit 0 ;;\nesac\nsleep 300\n' > "$WORK/bin/uv"
chmod 755 "$WORK/bin/uv"
printf 'schema = 1\n[mnn.target.uv]\ntimeout = 2\n' > "$WORK/short.toml"
start=$(date +%s)
run_mnn --disable-log --config "$WORK/short.toml" uv
assert_eq 1 "$?" "a step over its time limit fails the run"
assert_true "a step over its time limit is stopped at the limit" test "$(($(date +%s) - start))" -lt 30
assert_contains "exit 124" "$(cat "$WORK/out")" "the timed-out step reports exit 124"
run_mnn -n --skip uv,npm uv npm bun
assert_contains "targets: bun" "$(cat "$WORK/out")" "--skip removes the named targets from the selection"
run_mnn -n --skip nope uv
assert_eq 2 "$?" "an unknown target name to skip is a usage error"
test_finish
