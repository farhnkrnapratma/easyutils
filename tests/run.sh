#!/usr/bin/env bash
set -Eeuo pipefail

ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
SANDBOX=$(mktemp -d "${TMPDIR:-/tmp}/archive-tests.XXXXXX")
trap 'rm -rf -- "$SANDBOX"' EXIT

export HOME="$SANDBOX/home" XDG_CONFIG_HOME="$SANDBOX/config" XDG_DATA_HOME="$SANDBOX/data" XDG_STATE_HOME="$SANDBOX/state"
export XDG_CACHE_HOME="$SANDBOX/cache" TMPDIR="$SANDBOX"
mkdir -p -- "$HOME" "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" "$XDG_STATE_HOME" "$XDG_CACHE_HOME"
export LC_ALL=C.UTF-8
export NOTIFY_DRY_RUN=1

filter=${1-}
failed=0
ran=0
shopt -s nullglob
for test_file in "$ROOT"/tests/*/test_*.sh; do
  [[ -z $filter || $test_file == *"$filter"* ]] || continue
  ran=$((ran + 1))
  if ! bash "$test_file"; then
    failed=$((failed + 1))
  fi
done

if ((ran == 0)); then
  printf 'no tests matched\n' >&2
  exit 1
fi
if ((failed)); then
  printf '%d test file(s) failed\n' "$failed" >&2
  exit 1
fi
printf 'all %d test file(s) passed\n' "$ran"
