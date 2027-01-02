#!/usr/bin/env bash

# SPDX-FileCopyrightText: 2026 Farhan Kurnia Pratama
#
# SPDX-License-Identifier: MIT OR Apache-2.0

# Builds dist/easyutils-VERSION.tar.gz, install.sh and the checksum files. A clean
# tree is archived from HEAD, so the tarball is reproducible (commit time, git modes,
# gzip -n); a dirty tree is archived from a temporary stash commit for local tests.

set -Eeuo pipefail

root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
out=${1:-$root/dist}
cd -- "$root"

version=$(sed -n 's/^EASYUTILS_VERSION=//p' lib/std/version.sh)
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+(-(alpha|beta|rc)\.[0-9]{8}\.[1-9][0-9]*)?$ ]] || {
  printf 'dist: bad EASYUTILS_VERSION: %s\n' "$version" >&2
  exit 1
}
name=easyutils-$version
tree=$(git stash create 2> /dev/null || true)
tree=${tree:-HEAD}

mkdir -p -- "$out"
git archive --format=tar --prefix="$name/" "$tree" -- \
  bin lib share install.sh README.md LICENSE-MIT LICENSE-APACHE LICENSES \
  | gzip -n -9 > "$out/$name.tar.gz"
git show "$tree:install.sh" > "$out/install.sh"

cd -- "$out"
files=("$name.tar.gz" install.sh)
sha256sum -- "${files[@]}" > SHA256SUMS
sha512sum -- "${files[@]}" > SHA512SUMS
b2sum -- "${files[@]}" > B2SUMS
md5sum -- "${files[@]}" > MD5SUMS
printf '%s\n' "$out/$name.tar.gz"
