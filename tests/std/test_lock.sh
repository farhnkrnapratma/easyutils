#!/usr/bin/env bash

# SPDX-FileCopyrightText: 2026 Farhan Kurnia Pratama
#
# SPDX-License-Identifier: MIT OR Apache-2.0

set -uo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)
# shellcheck source=../lib/assert.sh
source -- "$ROOT/tests/lib/assert.sh"

WORK=$(mktemp -d "${TMPDIR:-/tmp}/stdlock.XXXXXX")
trap 'rm -rf -- "$WORK"' EXIT

fallback()
{
  bash -c '
    source "$1/lib/std/core.sh"
    std::core::import lock
    command() {
      if [[ $1 == -v && $2 == flock ]]; then return 1; fi
      builtin command "$@"
    }
    shift
    eval "$1"
  ' _ "$ROOT" "$1"
}

lock=$WORK/a.lock
mkdir "$lock.d"
printf '999999 Thu_Jan__1_00:00:00_1970\n' > "$lock.d/owner"
fallback "std::lock::try '$lock' && [[ \$(cut -d' ' -f1 '$lock.d/owner') == \$\$ ]] && std::lock::release && [[ ! -e '$lock.d' ]]"
assert_eq 0 "$?" "a lock left by a dead process is taken over and released"

sleep 30 &
holder=$!
mkdir "$lock.d"
printf '%s %s\n' "$holder" "$(ps -o lstart= -p "$holder" | tr -s '[:space:]' '_' | sed 's/_$//')" > "$lock.d/owner"
fallback "std::lock::try '$lock'"
assert_eq 1 "$?" "a lock held by a live process is respected"

printf '%s Thu_Jan__1_00:00:00_1970\n' "$holder" > "$lock.d/owner"
fallback "std::lock::try '$lock' && std::lock::release"
assert_eq 0 "$?" "a reused pid with another start time does not keep the lock"
kill "$holder" 2> /dev/null
wait "$holder" 2> /dev/null

flocked=$WORK/b.lock
bash -c 'source "$1/lib/std/core.sh"; std::core::import lock; std::lock::try "$2" && [[ $_STD_LOCK_FD != 9 ]] && ! (std::lock::try "$2") && std::lock::release' _ "$ROOT" "$flocked"
assert_eq 0 "$?" "flock uses a dynamic descriptor and blocks a second holder"

test_finish
