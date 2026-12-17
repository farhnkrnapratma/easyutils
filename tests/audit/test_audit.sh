#!/usr/bin/env bash

# SPDX-FileCopyrightText: 2026 Farhan Kurnia Pratama
#
# SPDX-License-Identifier: MIT OR Apache-2.0

set -uo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)
# shellcheck source=../lib/assert.sh
source -- "$ROOT/tests/lib/assert.sh"
AUDIT=$ROOT/bin/audit

WORK=$(mktemp -d "${TMPDIR:-/tmp}/audittest.XXXXXX")
trap 'rm -rf -- "$WORK"' EXIT
mode()
{
  stat -c '%a' -- "$1" 2> /dev/null || stat -f '%Lp' -- "$1"
}

tree=$WORK/tree
mkdir -p "$tree/sub"
touch "$tree/run.sh" "$tree/notes.txt" "$tree/id.pub" "$tree/.env" "$WORK/outside"
chmod 777 "$tree" "$tree/sub"
chmod 666 "$tree/notes.txt" "$tree/run.sh" "$tree/id.pub"
chmod 666 "$WORK/outside"
ln -s "$WORK/outside" "$tree/sub/link"

bash "$AUDIT" -a "$tree" > "$WORK/out" 2>&1
assert_eq 0 "$?" "audit-only succeeds"
assert_eq 666 "$(mode "$tree/notes.txt")" "audit-only changes nothing"
assert_contains "Unencrypted .env file" "$(cat "$WORK/out")" "an .env file is reported"

bash "$AUDIT" "$tree" > "$WORK/out" 2>&1
assert_eq 0 "$?" "hardening succeeds"
assert_eq 700 "$(mode "$tree")" "directories become 700"
assert_eq 700 "$(mode "$tree/sub")" "nested directories become 700"
assert_eq 700 "$(mode "$tree/run.sh")" "scripts become 700"
assert_eq 600 "$(mode "$tree/notes.txt")" "files become 600"
assert_eq 644 "$(mode "$tree/id.pub")" "public keys become 644"
assert_eq 666 "$(mode "$WORK/outside")" "a symlink target outside the tree is untouched"

bash "$AUDIT" "$tree" > "$WORK/out" 2>&1
assert_contains "already hardened" "$(cat "$WORK/out")" "a second run has nothing to do"

bash "$AUDIT" --bogus > /dev/null 2>&1
assert_eq 2 "$?" "an unknown option is a usage error"
bash "$AUDIT" > /dev/null 2>&1
assert_eq 2 "$?" "a missing directory is a usage error"
HOME=$tree bash "$AUDIT" "$tree" > /dev/null 2>&1
assert_eq 1 "$?" "the home directory is refused"
assert_eq "audit (easyutils) $EU_VERSION" "$(bash "$AUDIT" -V)" "--version prints the suite version"

test_finish
