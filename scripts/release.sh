#!/usr/bin/env bash

# SPDX-FileCopyrightText: 2026 Farhan Kurnia Pratama
#
# SPDX-License-Identifier: MIT OR Apache-2.0

# Signs and publishes the draft GitHub release CI built for a tag. It rebuilds the
# archive from the tag, refuses to sign when it differs from CI's, signs the checksum
# files with the release key (gpg asks through pinentry), publishes the release, then
# uploads install.sh (and latest, for a stable release) to sh.fkp.my.id with the local
# wrangler login, so no storage credential lives in CI.

set -Eeuo pipefail

readonly KEY=440D2C6DF110AF257A97C26507723A92A04788B3
readonly REPO=farhnkrnapratma/easyutils
readonly BUCKET=easyutils-sh

die()
{
  printf 'release: %s\n' "$*" >&2
  exit 1
}

tag=${1-}
[[ $tag =~ ^v[0-9]+\.[0-9]+\.[0-9]+(-rc\.[0-9]+)?$ ]] || die "usage: release.sh vX.Y.Z[-rc.N]"
version=${tag#v}
for cmd in gh gpg git nix bunx; do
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

if [[ $version == *-rc.* ]]; then
  gh release edit "$tag" -R "$REPO" --draft=false --prerelease
else
  gh release edit "$tag" -R "$REPO" --draft=false --latest
fi

put()
{
  bunx wrangler@4 r2 object put "$BUCKET/easyutils/$1" --remote --file "$2" \
    --content-type "$3" --cache-control "public, max-age=300"
}
cmp -s -- "$work/local/install.sh" "$work/tree/install.sh" || die "install.sh differs from the tag"
put install.sh "$work/local/install.sh" "text/x-shellscript; charset=utf-8"
if [[ $version != *-rc.* ]]; then
  printf '%s\n' "$tag" > "$work/latest"
  put latest "$work/latest" "text/plain; charset=utf-8"
fi
curl -fsSL https://sh.fkp.my.id/easyutils/install.sh | cmp -s - "$work/local/install.sh" \
  || printf 'release: warning: sh.fkp.my.id does not serve the new install.sh yet (cache)\n' >&2
printf 'release: %s is published and sh.fkp.my.id is updated\n' "$tag"
