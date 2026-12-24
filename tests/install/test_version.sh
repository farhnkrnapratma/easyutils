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
# install.sh runs main on its last line, so only these two functions are loaded from it.
eval "$(sed -n '/^eu_normalize_version()$/,/^}$/p; /^eu_older()$/,/^}$/p' "$ROOT/install.sh")"

valid()
{
  (eu_normalize_version "$1" > /dev/null 2>&1)
}

for v in 0.1.0-alpha.1 v0.1.0-beta.2 0.1.0-rc.10 0.1.0 1.0.0; do
  assert_true "$v is a valid version" valid "$v"
done
for v in 0.1.0-alpha 0.1.0-dev.1 0.1.0-alpha1 0.1 latest; do
  assert_false "$v is refused" valid "$v"
done
assert_eq 0.1.0-alpha.1 "$(eu_normalize_version v0.1.0-alpha.1)" "the leading v is dropped"

ordered=(1.0.0-rc.1 1.0.0 0.1.0-alpha.1 0.1.0-alpha.2 0.1.0-alpha.10 0.1.0-beta.1 0.1.0-rc.1 0.1.0-rc.2 0.1.0 0.1.1-alpha.1 0.2.0)
for ((i = 0; i + 1 < ${#ordered[@]}; i++)); do
  a=${ordered[i]} b=${ordered[i + 1]}
  assert_true "$a is older than $b" eu_older "$a" "$b"
  assert_false "$b is not older than $a" eu_older "$b" "$a"
done
assert_false "a version is not older than itself" eu_older 0.1.0-beta.1 0.1.0-beta.1
assert_true "update moves an installed 1.0.0 to a latest 0.1.0-alpha.1" eu_older 1.0.0 0.1.0-alpha.1
assert_false "update does not take 1.0.0 for a newer release than 0.1.0-alpha.1" eu_older 0.1.0-alpha.1 1.0.0
assert_true "update still refuses a latest 0.1.0-alpha.1 over an installed 0.1.0-alpha.2" eu_older 0.1.0-alpha.1 0.1.0-alpha.2

test_finish
