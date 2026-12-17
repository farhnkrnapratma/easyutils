#!/usr/bin/env bash
set -uo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)
# shellcheck source=../lib/assert.sh
source -- "$ROOT/tests/lib/assert.sh"
# shellcheck source=../../lib/std/core.sh
source -- "$ROOT/lib/std/core.sh"
std::core::import mnn/sync

WORK=$(mktemp -d "${TMPDIR:-/tmp}/mnnsync.XXXXXX")
trap 'rm -rf -- "$WORK"' EXIT
export HOME=$WORK/home GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
mkdir -p -- "$HOME"
mnn::sync::env_noninteractive

git init -q --bare "$WORK/remote.git"
git -C "$WORK/remote.git" symbolic-ref HEAD refs/heads/main
git clone -q "$WORK/remote.git" "$WORK/seed" 2> /dev/null
(cd "$WORK/seed" && echo one > f && git add f && git commit -qm one && git push -q origin HEAD:main) 2> /dev/null
git clone -q "$WORK/remote.git" "$WORK/work" 2> /dev/null
git clone -q "$WORK/remote.git" "$WORK/other" 2> /dev/null

push_from_other()
{
  (cd "$WORK/other" && git pull -q --ff-only origin main && echo "$1" > "$1.txt" && git add "$1.txt" && git commit -qm "$1" && git push -q origin HEAD:main) 2> /dev/null
}

run_argv()
{
  "${_SYNC_ARGV[@]}" > /dev/null 2>&1
}

push_from_other two
mnn::sync::vcs_argv git fetch "$WORK/work" 0
run_argv
assert_eq 0 "$?" "git fetch job succeeds"
assert_eq "$(git -C "$WORK/remote.git" rev-parse main)" "$(git -C "$WORK/work" rev-parse origin/main)" "fetch updates the remote-tracking branch"
assert_true "fetch leaves the checked-out branch alone" test "$(git -C "$WORK/work" rev-parse HEAD)" != "$(git -C "$WORK/remote.git" rev-parse main)"

mnn::sync::worktree_clean git "$WORK/work"
assert_eq 0 "$?" "a clean git worktree is reported clean"
mnn::sync::vcs_argv git pull "$WORK/work" 0
run_argv
assert_eq 0 "$?" "clean git pull fast-forwards"
assert_eq "$(git -C "$WORK/remote.git" rev-parse main)" "$(git -C "$WORK/work" rev-parse HEAD)" "pull brings HEAD to the remote commit"

echo dirty >> "$WORK/work/f"
mnn::sync::worktree_clean git "$WORK/work"
assert_eq 1 "$?" "a modified tracked file makes the worktree dirty"
git -C "$WORK/work" checkout -q -- f
: > "$WORK/work/untracked.txt"
mnn::sync::worktree_clean git "$WORK/work"
assert_eq 1 "$?" "an untracked file makes the worktree dirty"
rm -f -- "$WORK/work/untracked.txt"

push_from_other three
git -C "$WORK/work" fetch -q origin
(cd "$WORK/work" && echo local > local.txt && git add local.txt && git commit -qm local) 2> /dev/null
local_head=$(git -C "$WORK/work" rev-parse HEAD)
mnn::sync::worktree_clean git "$WORK/work"
assert_eq 0 "$?" "a committed but clean worktree is clean"
mnn::sync::vcs_argv git pull "$WORK/work" 0
run_argv
diverged_rc=$?
assert_true "diverged history: pull --ff-only refuses" test "$diverged_rc" -ne 0
assert_eq "$local_head" "$(git -C "$WORK/work" rev-parse HEAD)" "diverged history is not merged or rewritten"

mnn::sync::worktree_clean git "$WORK/nope"
assert_eq 1 "$?" "a missing git path is not reported clean"

mnn::sync::worktree_clean fossil "$WORK/work"
assert_eq 1 "$?" "an unreadable worktree is never reported clean"

mnn::sync::vcs_argv git pull "$WORK/work" 0
assert_eq "" "${_SYNC_FOLLOW[*]-}" "git pull has no follow-up command"

mnn::sync::vcs_argv hg pull "$WORK/hgrepo" 0
assert_eq "hg -R $WORK/hgrepo update --quiet" "${_SYNC_FOLLOW[*]-}" "hg pull is followed by update"
mnn::sync::vcs_argv hg fetch "$WORK/hgrepo" 0
assert_eq "" "${_SYNC_FOLLOW[*]-}" "hg fetch does not update the working copy"

mnn::sync::vcs_argv fossil pull "$WORK/fossilwc" 0
assert_eq "fossil --chdir $WORK/fossilwc update" "${_SYNC_FOLLOW[*]-}" "fossil pull is followed by update"
mnn::sync::vcs_argv fossil fetch "$WORK/fossilwc" 0
assert_eq "" "${_SYNC_FOLLOW[*]-}" "fossil fetch does not update the working copy"

mnn::sync::vcs_argv svn update "$WORK/svnwc" 1
assert_contains "status" "${_SYNC_ARGV[*]}" "svn dry run reports status instead of updating"

mnn::sync::vcs_argv git pull "$WORK/work" 0
assert_eq "" "${_SYNC_FOLLOW[*]-}" "a stale follow-up from hg does not leak into git"

mnn::sync::vcs_argv bzr pull "$WORK/x" 0
assert_eq 1 "$?" "an unknown vcs is refused"

mnn::sync::rsync_argv "$WORK/src/" "$WORK/dst/" 0 0
assert_contains "--partial" "${_SYNC_ARGV[*]}" "rsync keeps partial transfers"
assert_eq "" "$(grep -o -- '--delete' <<< "${_SYNC_ARGV[*]}")" "rsync without delete has no --delete"
mnn::sync::rsync_argv "$WORK/src/" "$WORK/dst/" 1 0
assert_contains "--delete" "${_SYNC_ARGV[*]}" "rsync delete = true adds --delete"
mnn::sync::rsync_argv "$WORK/src/" "$WORK/dst/" 0 1
assert_contains "-n" "${_SYNC_ARGV[*]}" "rsync dry run adds -n"
assert_eq "-- $WORK/src/ $WORK/dst/" "${_SYNC_ARGV[*]: -3}" "rsync separates paths with --"

mnn::sync::rsync_argv "$WORK/src/" "$WORK/dst/" 0 0 --rsync-path=/bin/sh
assert_eq 1 "$?" "rsync --rsync-path is refused"
mnn::sync::rsync_argv "$WORK/src/" "$WORK/dst/" 0 0 -e ssh
assert_eq 1 "$?" "rsync -e is refused"
mnn::sync::rsync_argv "$WORK/src/" "$WORK/dst/" 0 0 --remove-source-files
assert_eq 1 "$?" "rsync --remove-source-files is refused"

if command -v hg > /dev/null 2>&1; then
  export HGUSER=t HGPLAIN=1
  hg init "$WORK/hgremote"
  echo one > "$WORK/hgremote/f"
  hg -R "$WORK/hgremote" add -q "$WORK/hgremote/f" && hg -R "$WORK/hgremote" commit -q -m one
  hg clone -q "$WORK/hgremote" "$WORK/hgwork"
  hg clone -q "$WORK/hgremote" "$WORK/hgother"
  echo two > "$WORK/hgother/g" && hg -R "$WORK/hgother" add -q "$WORK/hgother/g" && hg -R "$WORK/hgother" commit -q -m two
  hg -R "$WORK/hgother" push -q "$WORK/hgremote" > /dev/null 2>&1
  mnn::sync::worktree_clean hg "$WORK/hgwork"
  assert_eq 0 "$?" "a clean hg worktree is reported clean"
  mnn::sync::vcs_argv hg pull "$WORK/hgwork" 0
  run_argv
  assert_eq 0 "$?" "hg pull succeeds"
  assert_eq "$(hg -R "$WORK/hgremote" log -r tip -T '{node}')" "$(hg -R "$WORK/hgwork" log -r tip -T '{node}')" "hg pull brings the clone to the remote tip"
  "${_SYNC_FOLLOW[@]}" > /dev/null 2>&1
  assert_true "hg update checks out the pulled file" test -f "$WORK/hgwork/g"
  echo dirty >> "$WORK/hgwork/f"
  mnn::sync::worktree_clean hg "$WORK/hgwork"
  assert_eq 1 "$?" "a modified hg file makes the worktree dirty"
  hg -R "$WORK/hgwork" revert -q "$WORK/hgwork/f"
else
  printf 'hg not installed; skipping real hg checks\n'
fi

if command -v svn > /dev/null 2>&1; then
  svnadmin create "$WORK/svnrepo"
  svn checkout -q "file://$WORK/svnrepo" "$WORK/svnseed" 2> /dev/null
  echo one > "$WORK/svnseed/f" && svn add -q "$WORK/svnseed/f" && svn commit -q -m one "$WORK/svnseed" > /dev/null 2>&1
  svn checkout -q "file://$WORK/svnrepo" "$WORK/svnwork" 2> /dev/null
  svn checkout -q "file://$WORK/svnrepo" "$WORK/svnother" 2> /dev/null
  echo two > "$WORK/svnother/g" && svn add -q "$WORK/svnother/g" && svn commit -q -m two "$WORK/svnother" > /dev/null 2>&1
  mnn::sync::worktree_clean svn "$WORK/svnwork"
  assert_eq 0 "$?" "a clean svn working copy is reported clean"
  mnn::sync::vcs_argv svn update "$WORK/svnwork" 0
  run_argv
  assert_eq 0 "$?" "svn update succeeds"
  assert_eq "$(svnlook youngest "$WORK/svnrepo")" "$(svn info --show-item revision "$WORK/svnwork")" "svn update brings the working copy to the head revision"
  echo dirty >> "$WORK/svnwork/f"
  mnn::sync::worktree_clean svn "$WORK/svnwork"
  assert_eq 1 "$?" "a modified svn file makes the working copy dirty"
  svn revert -q "$WORK/svnwork/f"
  : > "$WORK/svnwork/untracked.txt"
  mnn::sync::worktree_clean svn "$WORK/svnwork"
  assert_eq 1 "$?" "an unversioned svn file makes the working copy dirty"
  rm -f -- "$WORK/svnwork/untracked.txt"
  mnn::sync::worktree_clean svn "$WORK"
  assert_eq 1 "$?" "a directory that is not a working copy is not reported clean"
else
  printf 'svn not installed; skipping real svn checks\n'
fi

if command -v fossil > /dev/null 2>&1; then
  export FOSSIL_HOME=$WORK/fossilhome
  fossil new "$WORK/fossilremote.fossil" --admin-user t > /dev/null 2>&1
  mkdir -p "$WORK/fossilwc"
  fossil --chdir "$WORK/fossilwc" open "$WORK/fossilremote.fossil" > /dev/null 2>&1
  echo one > "$WORK/fossilwc/f"
  fossil --chdir "$WORK/fossilwc" add f > /dev/null 2>&1
  fossil --chdir "$WORK/fossilwc" commit -q -m one --user t > /dev/null 2>&1
  fossil clone "$WORK/fossilremote.fossil" "$WORK/fossilwork.fossil" > /dev/null 2>&1
  mkdir -p "$WORK/fossilwork"
  fossil --chdir "$WORK/fossilwork" open "$WORK/fossilwork.fossil" > /dev/null 2>&1
  echo two > "$WORK/fossilwc/g"
  fossil --chdir "$WORK/fossilwc" add g > /dev/null 2>&1
  fossil --chdir "$WORK/fossilwc" commit -q -m two --user t > /dev/null 2>&1
  mnn::sync::worktree_clean fossil "$WORK/fossilwork"
  assert_eq 0 "$?" "a clean fossil checkout is reported clean"
  mnn::sync::vcs_argv fossil pull "$WORK/fossilwork" 0
  run_argv
  assert_eq 0 "$?" "fossil pull succeeds"
  "${_SYNC_FOLLOW[@]}" > /dev/null 2>&1
  assert_true "fossil update checks out the pulled file" test -f "$WORK/fossilwork/g"
  echo dirty >> "$WORK/fossilwork/f"
  mnn::sync::worktree_clean fossil "$WORK/fossilwork"
  assert_eq 1 "$?" "a modified fossil file makes the checkout dirty"
  fossil --chdir "$WORK/fossilwork" revert -q f > /dev/null 2>&1
  mnn::sync::worktree_clean fossil "$WORK/fossilwork"
  assert_eq 0 "$?" "reverting the fossil file makes the checkout clean again"
  mnn::sync::worktree_clean fossil "$WORK"
  assert_eq 1 "$?" "a directory that is not a fossil checkout is not reported clean"
else
  printf 'fossil not installed; skipping real fossil checks\n'
fi

test_finish
