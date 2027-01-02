#!/usr/bin/env bash

# SPDX-FileCopyrightText: 2026 Farhan Kurnia Pratama
#
# SPDX-License-Identifier: MIT OR Apache-2.0

# Signs and publishes the draft GitHub release CI built for a tag. It rebuilds the
# archive from the tag, refuses to sign when it differs from CI's, signs the checksum
# files with the release key (gpg asks through pinentry) and publishes the release; the
# approved hold-publish job in CircleCI then uploads install.sh and latest to sh.fkp.my.id.

set -Eeuo pipefail

readonly KEY=440D2C6DF110AF257A97C26507723A92A04788B3
readonly REPO=farhnkrnapratma/easyutils

die()
{
  printf 'release: %s\n' "$*" >&2
  exit 1
}

tag=${1-}
[[ $tag =~ ^v[0-9]+\.[0-9]+\.[0-9]+(-(alpha|beta|rc)\.[0-9]{8}\.[1-9][0-9]*)?$ ]] || die "usage: release.sh vX.Y.Z[-alpha|beta|rc.YYYYMMDD.N]"
version=${tag#v}
for cmd in gh gpg git nix; do
  command -v "$cmd" > /dev/null 2>&1 || die "$cmd is required (nix develop provides it)"
done

root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
work=$(mktemp -d "${TMPDIR:-/tmp}/eu-release.XXXXXX")
trap 'git -C "$root" worktree remove --force "$work/tree" > /dev/null 2>&1; rm -rf -- "$work"' EXIT

[[ $(gh release view "$tag" -R "$REPO" --json isDraft -q .isDraft) == true ]] \
  || die "$tag is not a draft release; has CI finished, or was it published already?"
git -C "$root" fetch -q origin "refs/tags/$tag:refs/tags/$tag"
git -C "$root" verify-tag "$tag" > /dev/null 2>&1 || die "$tag is not a signed tag"

mkdir -p -- "$work/ci" "$work/local"
gh release download "$tag" -R "$REPO" -D "$work/ci" -p 'SHA512SUMS' -p 'B2SUMS' -p 'SHA256SUMS' -p 'MD5SUMS'
git -C "$root" worktree add -q --detach "$work/tree" "$tag"
nix develop "$work/tree" -c bash "$work/tree/scripts/dist.sh" "$work/local" > /dev/null
for sums in SHA512SUMS B2SUMS SHA256SUMS MD5SUMS; do
  cmp -s -- "$work/ci/$sums" "$work/local/$sums" \
    || die "$sums from CI differs from the local build of $tag; not signing"
done
printf 'release: the CI build of %s matches the local build\n' "$tag"

for sums in SHA512SUMS B2SUMS SHA256SUMS; do
  gpg --local-user "$KEY" --armor --detach-sign --output "$work/ci/$sums.asc" "$work/ci/$sums"
  gpg --verify "$work/ci/$sums.asc" "$work/ci/$sums" 2> /dev/null || die "cannot verify $sums.asc"
done
gh release upload "$tag" -R "$REPO" --clobber "$work/ci/"*.asc

if [[ $version == *-* ]]; then
  gh release edit "$tag" -R "$REPO" --draft=false --prerelease
else
  gh release edit "$tag" -R "$REPO" --draft=false --latest
fi

printf 'release: %s is published; approve the hold-publish job in CircleCI to update sh.fkp.my.id\n' "$tag"
