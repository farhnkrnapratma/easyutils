#!/usr/bin/env bash

# SPDX-FileCopyrightText: 2027 Farhan Kurnia Pratama
#
# SPDX-License-Identifier: MIT OR Apache-2.0

set -uo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)
# shellcheck source=../lib/assert.sh
source -- "$ROOT/tests/lib/assert.sh"

WORK=$(mktemp -d "${TMPDIR:-/tmp}/release-scripts.XXXXXX")
trap 'rm -rf -- "$WORK"' EXIT
BASH_BIN=$(command -v bash)
mkdir -p -- "$WORK/empty"

good=(0.1.0 1.2.3 0.1.0-alpha.20270103.1 0.1.0-beta.20270104.12 2.0.0-rc.20271231.3)
bad=(0.1.0-alpha.1 0.1.0-alpha.2027013.1 0.1.0-alpha.20270103.0 0.1.0-alpha.20270103 0.1.0-dev.20270103.1 0.1)

# With an empty PATH release.sh stops at its gh check, right after the tag check, before it touches anything.
release_tag()
{
  PATH=$WORK/empty "$BASH_BIN" "$ROOT/scripts/release.sh" "$1" 2>&1
}
for v in "${good[@]}"; do
  assert_contains "gh is required" "$(release_tag "v$v")" "release.sh accepts v$v"
done
for v in "${bad[@]}"; do
  assert_contains "usage: release.sh" "$(release_tag "v$v")" "release.sh refuses v$v"
done

# dist.sh reads the version from the tree it sits in, so each run gets a copy with that version.
dist_version()
{
  rm -rf -- "$WORK/tree"
  mkdir -p -- "$WORK/tree/scripts" "$WORK/tree/lib/std"
  cp -- "$ROOT/scripts/dist.sh" "$WORK/tree/scripts/"
  printf 'EASYUTILS_VERSION=%s\n' "$1" > "$WORK/tree/lib/std/version.sh"
  GIT_CEILING_DIRECTORIES=$WORK "$BASH_BIN" "$WORK/tree/scripts/dist.sh" "$WORK/tree/out" 2>&1
}
for v in "${good[@]}"; do
  out=$(dist_version "$v")
  assert_false "dist.sh accepts $v" test -z "${out##*bad EASYUTILS_VERSION*}"
done
for v in "${bad[@]}"; do
  assert_contains "bad EASYUTILS_VERSION: $v" "$(dist_version "$v")" "dist.sh refuses $v"
done

test_finish
