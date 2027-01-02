#!/usr/bin/env bash

# SPDX-FileCopyrightText: 2026 Farhan Kurnia Pratama
#
# SPDX-License-Identifier: MIT OR Apache-2.0

set -uo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)
# shellcheck source=../lib/assert.sh
source -- "$ROOT/tests/lib/assert.sh"

eu_die()
{
  printf '%s\n' "$*" >&2
  exit 1
}
# install.sh runs main on its last line, so only these functions are loaded from it.
eval "$(sed -n '/^eu_normalize_version()$/,/^}$/p; /^eu_older()$/,/^}$/p; /^eu_legacy()$/,/^}$/p' "$ROOT/install.sh")"

valid()
{
  (eu_normalize_version "$1" > /dev/null 2>&1)
}

for v in 0.1.0-alpha.20270103.1 v0.1.0-beta.20270104.2 0.1.0-rc.20271231.10 0.1.0 0.10.0; do
  assert_true "$v is a valid version" valid "$v"
done
for v in 0.1.0-alpha 0.1.0-dev.1 0.1.0-alpha1 0.1 latest 1.0.0 v1.0.0-rc.1 1.2.3 \
  0.1.0-alpha.1 0.1.0-alpha.2027013.1 0.1.0-alpha.202701031.1 0.1.0-alpha.20270103.0 0.1.0-alpha.20270103 0.1.0-alpha.20270103.1.2; do
  assert_false "$v is refused" valid "$v"
done
assert_eq 0.1.0-alpha.20270103.1 "$(eu_normalize_version v0.1.0-alpha.20270103.1)" "the leading v is dropped"

ordered=(0.1.0-alpha.20270103.1 0.1.0-alpha.20270103.2 0.1.0-alpha.20270103.10 0.1.0-alpha.20270104.1 0.1.0-alpha.20271231.1
  0.1.0-beta.20270101.1 0.1.0-rc.20270101.1 0.1.0-rc.20270101.2 0.1.0 0.1.1-alpha.20270105.1 0.2.0
  1.0.0-alpha.1 1.0.0-rc.1 1.0.0-rc.2 1.0.0 1.0.1 1.1.0 2.0.0)
for ((i = 0; i + 1 < ${#ordered[@]}; i++)); do
  a=${ordered[i]} b=${ordered[i + 1]}
  assert_true "$a is older than $b" eu_older "$a" "$b"
  assert_false "$b is not older than $a" eu_older "$b" "$a"
done
assert_false "a version is not older than itself" eu_older 0.1.0-beta.1 0.1.0-beta.1
for v in 1.0.0 1.0.0-rc.1 1.0.0-rc.2 1.0.0-rc.3 1.0.1 1.1.0 2.0.0; do
  assert_true "$v is a legacy version that update replaces" eu_legacy "$v"
done
for v in 0.1.0-alpha.20270103.1 0.1.0 0.9.9 0.10.0; do
  assert_false "$v is a release, so update never goes back from it" eu_legacy "$v"
done
assert_true "eu_older still orders a legacy 1.x above any 0.x" eu_older 0.9.9 1.1.0
assert_true "update still refuses a latest 0.1.0-alpha.20270103.1 over an installed 0.1.0-alpha.20270103.2" \
  eu_older 0.1.0-alpha.20270103.1 0.1.0-alpha.20270103.2
assert_true "a later day is newer even with a smaller N" eu_older 0.1.0-alpha.20270103.9 0.1.0-alpha.20270104.1

test_finish
