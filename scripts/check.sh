#!/usr/bin/env bash

# SPDX-FileCopyrightText: 2026 Farhan Kurnia Pratama
#
# SPDX-License-Identifier: MIT OR Apache-2.0

# Lints every shell file, checks formatting and the manual pages, then runs the tests.

set -Eeuo pipefail

ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
cd -- "$ROOT"

mapfile -t shell_files < <(
  {
    shfmt -f bin lib scripts tests install.sh
    printf '%s\n' share/completions/bash/*
  } | LC_ALL=C sort -u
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
  shfmt -d -- "${shell_files[@]}" || status=1
else
  printf 'shfmt not found; skipping\n' >&2
  status=1
fi

step "man pages"
for page in share/man/man1/*.1; do
  if ! groff -man -Tutf8 -ww -z -- "$page" 2>&1 | {
    ! grep .
  }; then
    status=1
  fi
done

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

if command -v bun > /dev/null 2>&1; then
  step "release gate"
  bun test scripts/ || status=1
else
  printf 'bun not found; skipping the release gate tests\n' >&2
fi

if ((status == 0)); then
  printf 'check passed\n'
else
  printf 'check failed\n' >&2
fi
exit "$status"
