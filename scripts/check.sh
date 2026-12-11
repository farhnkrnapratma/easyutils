#!/usr/bin/env bash
set -Eeuo pipefail

ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
cd -- "$ROOT"

mapfile -d '' shell_files < <(
  find . \( -path ./node_modules -o -path ./graphify-out -o -path ./.git -o -path ./.claude -o -path ./confidentials \) -prune -o \
    -type f \( -name '*.sh' -o -name 'setup.sh' \) -print0 | sort -z
)

status=0
step()
{
  printf '==> %s\n' "$1"
}

step "bash -n"
for f in "${shell_files[@]}"; do
  bash -n -- "$f" || status=1
done

if command -v shellcheck > /dev/null 2>&1; then
  step "shellcheck -S style"
  shellcheck -S style -- "${shell_files[@]}" || status=1
else
  printf 'shellcheck not found; skipping\n' >&2
  status=1
fi

if command -v shfmt > /dev/null 2>&1; then
  step "shfmt -d"
  shfmt -d -i 2 -ci -fn -sr -bn -- "${shell_files[@]}" || status=1
else
  printf 'shfmt not found; skipping\n' >&2
  status=1
fi

step "tests"
bash tests/run.sh || status=1

if command -v python3 > /dev/null 2>&1 && python3 -c 'import sys; sys.exit(sys.version_info < (3, 11))'; then
  step "toml oracle"
  oracle_rc=0
  python3 -I tests/oracle/oracle.py 1 400 || oracle_rc=$?
  if ((oracle_rc == 77)); then
    printf 'WARNING: TOML oracle skipped: this Python tomllib is TOML 1.0; the parser targets 1.1 (Python 3.15+)\n' >&2
  elif ((oracle_rc != 0)); then
    status=1
  fi
else
  printf 'python3 3.11+ not found; skipping TOML oracle\n' >&2
fi

if ((status == 0)); then
  printf 'check passed\n'
else
  printf 'check failed\n' >&2
fi
exit "$status"
