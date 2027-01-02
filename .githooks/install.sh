#!/usr/bin/env bash

set -euo pipefail

hooks_dir=$(git rev-parse --git-path hooks 2> /dev/null) || exit 0
repo_root=$(git rev-parse --show-toplevel)
mkdir -p -- "$hooks_dir"

for hook in pre-commit commit-msg; do
  src="$repo_root/.githooks/$hook"
  [ -f "$src" ] || continue
  cp -- "$src" "$hooks_dir/$hook"
  chmod +x -- "$hooks_dir/$hook"
done
