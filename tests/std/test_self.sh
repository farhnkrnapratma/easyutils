#!/usr/bin/env bash

# SPDX-FileCopyrightText: 2027 Farhan Kurnia Pratama
#
# SPDX-License-Identifier: MIT OR Apache-2.0

set -uo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)
# shellcheck source=../lib/assert.sh
source -- "$ROOT/tests/lib/assert.sh"

WORK=$(mktemp -d "${TMPDIR:-/tmp}/stdself.XXXXXX")
trap 'rm -rf -- "$WORK"' EXIT

# The stat shim reports OWNER as the owner of every path, so no real root-owned tree is needed.
scope()
{
  local owner=$1 base=$2
  mkdir -p -- "$WORK/shim"
  printf '#!/bin/sh\necho %s\n' "$owner" > "$WORK/shim/stat"
  chmod +x -- "$WORK/shim/stat"
  PATH=$WORK/shim:$PATH bash -c '
    source "$1/lib/std/core.sh"
    std::core::import self
    if std::self::system_install "$2"; then echo system; else echo user; fi
  ' _ "$ROOT" "$base"
}

installer_prefix=$(sed -n '/^eu_resolve_prefix()/,/^}/s#^ *EU_PREFIX=\(/.*\)$#\1#p' "$ROOT/install.sh")
library_prefix=$(bash -c 'source "$1/lib/std/core.sh"; std::core::import self; printf %s "$STD_SELF_SYSTEM_PREFIX"' _ "$ROOT")
assert_eq "$installer_prefix" "$library_prefix" "the library and install.sh agree on the --system prefix"
# shellcheck disable=SC2016 # the installer's own variable names are meant literally
assert_contains 'EU_BASE=$EU_PREFIX/share/easyutils' "$(cat "$ROOT/install.sh")" "install.sh keeps its tree under PREFIX/share/easyutils"

assert_eq system "$(scope 0 /usr/local/share/easyutils)" "a root-owned /usr/local install is a system install"
assert_eq user "$(scope 501 /usr/local/share/easyutils)" "a /usr/local install owned by a user stays a user install"
assert_eq user "$(scope 0 /home/me/.local/share/easyutils)" "a root-owned tree outside /usr/local is not a system install"

test_finish
