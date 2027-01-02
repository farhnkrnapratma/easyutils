#!/usr/bin/env bash

# SPDX-FileCopyrightText: 2026 Farhan Kurnia Pratama
#
# SPDX-License-Identifier: MIT OR Apache-2.0

# Builds signed releases, serves them on 127.0.0.1 and drives install.sh through
# install, update, rollback, tampering, tool selection, uninstall and purge.

set -uo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)
# shellcheck source=../lib/assert.sh
source -- "$ROOT/tests/lib/assert.sh"

for cmd in python3 gpg git sha512sum b2sum sha256sum md5sum curl; do
  if ! command -v "$cmd" > /dev/null 2>&1; then
    printf 'test_install.sh: skipped, %s is missing\n' "$cmd"
    exit 0
  fi
done

if ! git -C "$ROOT" rev-parse --is-inside-work-tree > /dev/null 2>&1; then
  printf 'test_install.sh: skipped, not a git checkout\n'
  exit 0
fi

WORK=$(mktemp -d "${TMPDIR:-/tmp}/eu-e2e.XXXXXX")
SERVER=
cleanup()
{
  [[ -z $SERVER ]] || kill "$SERVER" 2> /dev/null
  gpgconf --homedir "$WORK/gnupg" --kill all > /dev/null 2>&1
  gpgconf --homedir "$WORK/evil" --kill all > /dev/null 2>&1
  rm -rf -- "$WORK"
}
trap cleanup EXIT

newkey()
{
  mkdir -m 700 "$1"
  gpg --homedir "$1" --batch --quiet --passphrase '' --quick-gen-key "$2 <$2@example.invalid>" ed25519 sign never 2> /dev/null
  gpg --homedir "$1" --batch --with-colons --list-keys 2> /dev/null | awk -F: '$1 == "fpr" { print $10; exit }'
}
FPR=$(newkey "$WORK/gnupg" release)
newkey "$WORK/evil" evil > /dev/null
gpg --homedir "$WORK/gnupg" --batch --armor --export "$FPR" > "$WORK/release.asc"

sign()
{
  local dir=$1 home=${2:-$WORK/gnupg} f
  for f in SHA512SUMS B2SUMS SHA256SUMS; do
    rm -f -- "$dir/$f.asc"
    gpg --homedir "$home" --batch --yes --armor --detach-sign --output "$dir/$f.asc" "$dir/$f" 2> /dev/null
  done
}

sums()
{
  (cd -- "$1" && for pair in sha256sum:SHA256SUMS sha512sum:SHA512SUMS b2sum:B2SUMS md5sum:MD5SUMS; do
    "${pair%%:*}" -- easyutils-*.tar.gz install.sh > "${pair##*:}"
  done)
}

# Release the tree version straight from the tree, and a v0.1.0-alpha.20270104.2 / broken v0.1.0-alpha.20270104.3 derived from it.
mkdir -p "$WORK/www/v$EU_VERSION"
"$ROOT/scripts/dist.sh" "$WORK/www/v$EU_VERSION" > /dev/null || exit 1
sign "$WORK/www/v$EU_VERSION"

derive()
{
  local from=$1 to=$2 broken=${3-} dir=$WORK/www/v$2 src=$WORK/build
  rm -rf -- "$src"
  mkdir -p -- "$src" "$dir"
  tar -xzf "$WORK/www/v$from/easyutils-$from.tar.gz" -C "$src"
  mv -- "$src/easyutils-$from" "$src/easyutils-$to"
  sed -i "s/^EASYUTILS_VERSION=.*/EASYUTILS_VERSION=$to/" "$src/easyutils-$to/lib/std/version.sh"
  if [[ -n $broken ]]; then
    printf '#!/usr/bin/env bash\nexit 1\n' > "$src/easyutils-$to/bin/run"
  fi
  tar -czf "$dir/easyutils-$to.tar.gz" -C "$src" "easyutils-$to"
  cp -- "$src/easyutils-$to/install.sh" "$dir/install.sh"
  sums "$dir"
  sign "$dir"
}
derive "$EU_VERSION" 0.1.0-alpha.20270104.2
derive "$EU_VERSION" 0.1.0-alpha.20270104.3 broken

printf 'v%s\n' "$EU_VERSION" > "$WORK/www/latest"
(cd -- "$WORK/www" && exec python3 -u -m http.server 0 --bind 127.0.0.1 > "$WORK/server.log" 2>&1) &
SERVER=$!
for _ in $(seq 50); do
  PORT=$(sed -n 's/.*port \([0-9][0-9]*\).*/\1/p' "$WORK/server.log" | head -1)
  [[ -n $PORT ]] && break
  sleep 0.1
done
[[ -n ${PORT-} ]] || {
  printf 'test_install.sh: http server did not start\n' >&2
  exit 1
}

export HOME=$WORK/home XDG_CONFIG_HOME=$WORK/home/.config XDG_STATE_HOME=$WORK/home/.local/state XDG_DATA_HOME=$WORK/home/.local/share
mkdir -p "$HOME"
export EASYUTILS_TEST_URL=http://127.0.0.1:$PORT EASYUTILS_TEST_KEY=$WORK/release.asc EASYUTILS_TEST_FINGERPRINT=$FPR
PREFIX="$WORK/pre fix"
BASE=$PREFIX/share/easyutils
INSTALLER=$WORK/www/v$EU_VERSION/install.sh

inst()
{
  bash "$INSTALLER" "$@" --prefix "$PREFIX" > "$WORK/out" 2>&1
}

inst --only run,rnm
assert_eq 0 "$?" "install --only succeeds"
assert_eq "run (easyutils) $EU_VERSION" "$("$PREFIX/bin/run" -V 2> /dev/null)" "installed run reports the tree version"
assert_true "rnm is linked" test -L "$PREFIX/bin/rnm"
assert_false "mnn is not linked" test -e "$PREFIX/bin/mnn"
assert_true "run's man page is linked" test -L "$PREFIX/share/man/man1/run.1"
assert_false "mnn's completion is not linked" test -e "$PREFIX/share/bash-completion/completions/mnn"
assert_eq "run rnm" "$(cat "$BASE/TOOLS")" "the selection is recorded"
assert_contains "signature ok" "$(cat "$WORK/out")" "the signature is checked"

inst
assert_contains "already installed" "$(cat "$WORK/out")" "a second install is a no-op"

printf 'v0.1.0-alpha.20270104.2\n' > "$WORK/www/latest"
inst update
assert_eq 0 "$?" "update succeeds"
assert_eq "run (easyutils) 0.1.0-alpha.20270104.2" "$("$PREFIX/bin/run" -V 2> /dev/null)" "update installs 0.1.0-alpha.20270104.2"
assert_eq "run rnm" "$(cat "$BASE/TOOLS")" "update keeps the selection"
assert_true "the previous version is kept" test -d "$BASE/versions/$EU_VERSION"

inst update
assert_contains "already the latest" "$(cat "$WORK/out")" "update is a no-op on the latest"

real_mv=$(command -v mv)
mkdir -p "$WORK/bsd"
cat > "$WORK/bsd/mv" << MV
#!/bin/sh
printf '%s\n' "\$1" >> "$WORK/bsd-mv.log"
case \$1 in
  -T*) exit 64 ;;
  -h*) shift && exec "$real_mv" -Tf "\$@" ;;
esac
exec "$real_mv" "\$@"
MV
chmod +x "$WORK/bsd/mv"
PATH=$WORK/bsd:$PATH inst --version "v$EU_VERSION"
assert_eq 0 "$?" "an install with a BSD mv succeeds"
assert_contains "-hf" "$(cat "$WORK/bsd-mv.log")" "a BSD mv swaps current with -h"
assert_eq "versions/$EU_VERSION" "$(readlink "$BASE/current")" "a BSD mv points current at the new version"
set -- "$BASE"/.current.*
assert_false "a BSD mv leaves no temporary link" test -e "$1"
inst --version v0.1.0-alpha.20270104.2
assert_eq "run (easyutils) 0.1.0-alpha.20270104.2" "$("$PREFIX/bin/run" -V 2> /dev/null)" "switching back to 0.1.0-alpha.20270104.2 works"

mkdir -p "$WORK/watch"
for cmd in mv rm; do
  real=$(command -v "$cmd")
  cat > "$WORK/watch/$cmd" << WATCH
#!/bin/sh
"$real" "\$@"
status=\$?
[ -d "$BASE/current/bin" ] || echo "current missing after $cmd \$*" >> "$WORK/watch.log"
[ -e "$PREFIX/bin/run" ] || echo "run link missing after $cmd \$*" >> "$WORK/watch.log"
exit \$status
WATCH
  chmod +x "$WORK/watch/$cmd"
done
: > "$WORK/watch.log"
PATH=$WORK/watch:$PATH inst --version "v$EU_VERSION"
assert_eq 0 "$?" "an update with watched mv and rm succeeds"
PATH=$WORK/watch:$PATH inst --version "v$EU_VERSION" --force
assert_eq 0 "$?" "a same-version --force reinstall succeeds"
assert_eq "" "$(cat "$WORK/watch.log")" "current and the tool links never go missing during an update or a reinstall"
inst version
assert_contains "$EU_VERSION (" "$(cat "$WORK/out")" "a same-version reinstall still reports the plain version"
assert_false "a same-version reinstall drops the old copy" test -d "$BASE/versions/$EU_VERSION"
inst --version v0.1.0-alpha.20270104.2
assert_eq "run (easyutils) 0.1.0-alpha.20270104.2" "$("$PREFIX/bin/run" -V 2> /dev/null)" "switching back to 0.1.0-alpha.20270104.2 after a reinstall works"

mkdir "$BASE/.lock"
inst --force
assert_eq 1 "$?" "a second installer stops while the lock is held"
assert_contains "another installer is running" "$(cat "$WORK/out")" "the held lock is reported"
assert_true "the running installer's lock is left in place" test -d "$BASE/.lock"
rmdir "$BASE/.lock"

printf 'v%s\n' "$EU_VERSION" > "$WORK/www/latest"
inst update
assert_eq 1 "$?" "update refuses a latest that is older than the installed version"
assert_contains "older than the installed" "$(cat "$WORK/out")" "the downgrade refusal is explained"
printf 'v0.1.0-alpha.20270104.2\n' > "$WORK/www/latest"

inst --version v0.1.0-alpha.20270104.3
assert_eq 1 "$?" "a release that fails its self-test is refused"
assert_eq "run (easyutils) 0.1.0-alpha.20270104.2" "$("$PREFIX/bin/run" -V 2> /dev/null)" "a failed self-test rolls back to 0.1.0-alpha.20270104.2"

cp -- "$WORK/www/v0.1.0-alpha.20270104.2/easyutils-0.1.0-alpha.20270104.2.tar.gz" "$WORK/good.tar.gz"
printf 'x' >> "$WORK/www/v0.1.0-alpha.20270104.2/easyutils-0.1.0-alpha.20270104.2.tar.gz"
inst --version v0.1.0-alpha.20270104.2 --force
assert_eq 1 "$?" "a tampered archive is refused"
assert_contains "checksum mismatch" "$(cat "$WORK/out")" "the refusal names the checksum"
cp -- "$WORK/good.tar.gz" "$WORK/www/v0.1.0-alpha.20270104.2/easyutils-0.1.0-alpha.20270104.2.tar.gz"

sign "$WORK/www/v0.1.0-alpha.20270104.2" "$WORK/evil"
inst --version v0.1.0-alpha.20270104.2 --force
assert_eq 1 "$?" "a signature from another key is refused"
assert_contains "bad signature" "$(cat "$WORK/out")" "the refusal names the signature"
sign "$WORK/www/v0.1.0-alpha.20270104.2"

rm -f -- "$WORK/www/v0.1.0-alpha.20270104.2/"*.asc
inst --version v0.1.0-alpha.20270104.2 --force
assert_eq 1 "$?" "a missing signature is refused when gpg is available"
sign "$WORK/www/v0.1.0-alpha.20270104.2"

mkdir -p "$WORK/nogpg"
IFS=: read -r -a path_dirs <<< "$PATH"
for dir in "${path_dirs[@]}"; do
  for cmd in "$dir"/*; do
    name=${cmd##*/}
    [[ -x $cmd && ! -d $cmd && $name != gpg* && ! -e $WORK/nogpg/$name ]] && ln -s "$cmd" "$WORK/nogpg/$name"
  done
done
PATH=$WORK/nogpg "$WORK/nogpg/bash" "$INSTALLER" --version v0.1.0-alpha.20270104.2 --force --verify-signature --prefix "$PREFIX" > "$WORK/out" 2>&1
assert_eq 1 "$?" "--verify-signature fails without gpg"
PATH=$WORK/nogpg "$WORK/nogpg/bash" "$INSTALLER" --version v0.1.0-alpha.20270104.2 --force --prefix "$PREFIX" > "$WORK/out" 2>&1
assert_eq 0 "$?" "without gpg the checksum alone is accepted"
assert_contains "checking checksums only" "$(cat "$WORK/out")" "missing gpg is reported"

inst --exclude hop,mnn --version v0.1.0-alpha.20270104.2
assert_eq 0 "$?" "changing the selection reinstalls"
assert_eq "run rnm" "$(cat "$BASE/TOOLS")" "--exclude records the remaining tools"
inst --only mnn,run --version v0.1.0-alpha.20270104.2
assert_true "a newly selected tool is linked" test -L "$PREFIX/bin/mnn"
assert_false "a deselected tool is unlinked" test -e "$PREFIX/bin/rnm"
printf 'audit mnn run\n' > "$BASE/TOOLS"
inst --version v0.1.0-alpha.20270104.2
assert_eq 0 "$?" "an update with a saved tool that is no longer shipped succeeds"
assert_eq "mnn run" "$(cat "$BASE/TOOLS")" "a tool that is no longer shipped drops out of the selection"
printf 'audit\n' > "$BASE/TOOLS"
inst --version v0.1.0-alpha.20270104.2
assert_eq 2 "$?" "a selection with no shipped tool left asks for --only"
printf 'mnn run\n' > "$BASE/TOOLS"

inst --only nope
assert_eq 2 "$?" "an unknown tool is a usage error"
inst --only run --exclude mnn
assert_eq 2 "$?" "--only and --exclude cannot be combined"

inst --only run,mnn --version v0.1.0-alpha.20270104.2
rm -f -- "$PREFIX/bin/run"
printf 'mine\n' > "$PREFIX/bin/run"
inst --only run --version v0.1.0-alpha.20270104.2
assert_eq 1 "$?" "a foreign file at a link path is not replaced"
assert_eq mine "$(cat "$PREFIX/bin/run")" "the foreign file is untouched"
inst --only run --version v0.1.0-alpha.20270104.2 --force
assert_eq 0 "$?" "--force moves the foreign file aside"
assert_eq mine "$(cat "$BASE/backup/run")" "the foreign file is kept in backup/"
assert_true "run is linked again" test -L "$PREFIX/bin/run"
rm -rf -- "$BASE/backup"

head -c 3000 "$INSTALLER" | bash -s -- --prefix "$WORK/truncated" > /dev/null 2>&1
assert_false "a truncated installer installs nothing" test -e "$WORK/truncated"

HOME=$WORK/home "$PREFIX/bin/run" --self-update > "$WORK/out" 2>&1
assert_contains "already the latest" "$(cat "$WORK/out")" "run --self-update goes through the installed installer"
mkdir -p -- "$WORK/rootshim"
# shellcheck disable=SC2016 # the shim's own "$1" and "$@" are meant literally
printf '#!/bin/sh\nif [ "$1" = -u ]; then echo 0; else exec %s "$@"; fi\n' "$(command -v id)" > "$WORK/rootshim/id"
chmod +x -- "$WORK/rootshim/id"
HOME=$WORK/home PATH=$WORK/rootshim:$PATH "$PREFIX/bin/run" --self-update > "$WORK/out" 2>&1
assert_contains "user prefix as root" "$(cat "$WORK/out")" "root on a user install still updates that prefix, never --system"

# Releases are 0.x only, so a legacy 1.x install is made by hand from the installed tree.
legacy()
{
  local from
  from=$(readlink "$BASE/current")
  rm -rf -- "$BASE/versions/$1"
  cp -R -- "$BASE/$from" "$BASE/versions/$1"
  sed -i "s/^EASYUTILS_VERSION=.*/EASYUTILS_VERSION=$1/" "$BASE/versions/$1/lib/std/version.sh"
  ln -sfn "versions/$1" "$BASE/current"
}

inst --version v1.0.0
assert_eq 1 "$?" "a 1.x version cannot be requested"
assert_contains "invalid version" "$(cat "$WORK/out")" "the 1.x refusal names the version"
printf 'v1.0.0\n' > "$WORK/www/latest"
inst update
assert_eq 1 "$?" "a latest that names a 1.x version is refused"
printf 'v%s\n' "$EU_VERSION" > "$WORK/www/latest"

legacy 1.0.0
assert_eq "run (easyutils) 1.0.0" "$("$PREFIX/bin/run" -V 2> /dev/null)" "a legacy 1.0.0 install is in place"
inst update
assert_eq 0 "$?" "update moves a 1.0.0 install to the latest 0.x release"
assert_eq "run (easyutils) $EU_VERSION" "$("$PREFIX/bin/run" -V 2> /dev/null)" "update installs $EU_VERSION over 1.0.0"
out=$(cat "$WORK/out")
assert_eq "$out" "${out//older/}" "update over 1.0.0 does not report a downgrade"

legacy 1.1.0
assert_eq "run (easyutils) 1.1.0" "$("$PREFIX/bin/run" -V 2> /dev/null)" "a legacy 1.1.0 install is in place"
inst update
assert_eq 0 "$?" "update replaces a legacy 1.1.0 install with the latest 0.x release"
assert_eq "run (easyutils) $EU_VERSION" "$("$PREFIX/bin/run" -V 2> /dev/null)" "update installs $EU_VERSION over 1.1.0"

mkdir -p "$XDG_CONFIG_HOME/easyutils" "$XDG_STATE_HOME/easyutils/run"
printf 'schema = 1\n' > "$XDG_CONFIG_HOME/easyutils/run.toml"
inst uninstall
assert_eq 0 "$?" "uninstall succeeds"
assert_false "uninstall removes the links" test -e "$PREFIX/bin/run"
assert_false "uninstall removes the install directory" test -e "$BASE"
assert_true "uninstall keeps the configuration" test -f "$XDG_CONFIG_HOME/easyutils/run.toml"

real_rmdir=$(command -v rmdir)
mkdir -p "$WORK/race"
cat > "$WORK/race/rmdir" << RMDIR
#!/bin/sh
"$real_rmdir" "\$@" || exit
for last; do :; done
case \$last in */.lock) mkdir "\$last" ;; esac
RMDIR
chmod +x "$WORK/race/rmdir"
inst --only run --version v0.1.0-alpha.20270104.2
PATH=$WORK/race:$PATH inst uninstall
assert_eq 0 "$?" "uninstall succeeds when another installer takes the lock as it finishes"
assert_contains "another installer started" "$(cat "$WORK/out")" "uninstall reports the other installer"
assert_true "uninstall leaves the other installer's lock alone" test -d "$BASE/.lock"
rmdir "$BASE/.lock" "$BASE"

inst --only run --version v0.1.0-alpha.20270104.2
if setsid --help 2>&1 | grep -q -- --wait; then
  setsid -w "$BASH" "$INSTALLER" purge --prefix "$PREFIX" < /dev/null > "$WORK/out" 2>&1
  assert_eq 1 "$?" "purge without a terminal needs -y"
  assert_contains "pass -y to confirm without a terminal" "$(cat "$WORK/out")" "purge explains why it needs -y"
  out=$(cat "$WORK/out")
  assert_eq "$out" "${out//\/dev\/tty/}" "purge without a terminal prints no raw /dev/tty error"
fi
mkdir "$BASE/.lock"
mv "$BASE/current/bin/mnn" "$WORK/mnn.real"
printf '#!/bin/sh\ntouch "%s"\n' "$WORK/schedules-removed" > "$BASE/current/bin/mnn"
chmod +x "$BASE/current/bin/mnn"
inst purge -y
assert_eq 1 "$?" "purge stops while another installer holds the lock"
assert_contains "another installer is running" "$(cat "$WORK/out")" "purge reports the held lock"
assert_false "purge keeps the schedules when it cannot lock" test -e "$WORK/schedules-removed"
assert_true "purge keeps the configuration when it cannot lock" test -d "$XDG_CONFIG_HOME/easyutils"
mv -f "$WORK/mnn.real" "$BASE/current/bin/mnn"
rmdir "$BASE/.lock"
inst purge -y
assert_eq 0 "$?" "purge -y succeeds"
assert_false "purge removes the configuration" test -e "$XDG_CONFIG_HOME/easyutils"
assert_false "purge removes the state" test -e "$XDG_STATE_HOME/easyutils"

EASYUTILS_TEST_URL=https://example.com bash "$INSTALLER" --prefix "$PREFIX" > "$WORK/out" 2>&1
assert_eq 1 "$?" "the test URL override only accepts 127.0.0.1"

test_finish
