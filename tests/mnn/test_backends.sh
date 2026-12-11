#!/usr/bin/env bash

# SPDX-FileCopyrightText: 2026 Farhan Kurnia Pratama
#
# SPDX-License-Identifier: MIT OR Apache-2.0

set -uo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)
# shellcheck source=../lib/assert.sh
source -- "$ROOT/tests/lib/assert.sh"

render()
{
  bash -c 'source "$1/lib/std/core.sh"; std::core::import mnn/backends; shift; "$@"' _ "$ROOT" "$@" 2> /dev/null
}

spaced='/opt/my tools/bin/mnn'

out=$(render mnn::backends::render_service_script runit nightly "$spaced")
assert_contains "exec '/opt/my tools/bin/mnn' --scheduler nightly" "$out" "runit quotes a path with a space"

out=$(render mnn::backends::render_service_script sysvinit nightly "$spaced" alice)
assert_contains "start) su -s /bin/sh -c \"exec '/opt/my tools/bin/mnn' --scheduler nightly\" alice & ;;" "$out" "sysvinit runs the job as its user and quotes the path"

out=$(render mnn::backends::render_service_script dinit nightly "$spaced")
assert_contains 'command = "/opt/my tools/bin/mnn" --scheduler nightly' "$out" "dinit double-quotes the path"

out=$(render mnn::backends::render_service_script openrc nightly "$spaced" alice)
assert_contains 'command="/opt/my tools/bin/mnn"' "$out" "openrc keeps the whole path in command"
assert_contains 'command_args="--scheduler nightly"' "$out" "openrc passes the scheduler arguments"
assert_contains 'command_user="alice"' "$out" "openrc runs the job as its user"
assert_false "openrc refuses a missing user" render mnn::backends::render_service_script openrc nightly /usr/bin/mnn
assert_false "sysvinit refuses an unsafe user" render mnn::backends::render_service_script sysvinit nightly /usr/bin/mnn 'x;id'


out=$(render mnn::backends::render_launchd nightly '/opt/a&b/mnn')
assert_contains '<string>/opt/a&amp;b/mnn</string>' "$out" "launchd escapes XML in the path"
assert_contains '<string>id.my.fkp.easyutils.mnn.nightly</string>' "$out" "launchd uses the easyutils label"

# shellcheck disable=SC2016 # the dollar and backtick are meant literally
for bad in '/opt/a"b/mnn' '/opt/$HOME/mnn' '/opt/a`id`/mnn' '/opt/50%/mnn' $'/opt/a\nb/mnn' 'relative/mnn' "/opt/it's/mnn"; do
  for init in runit sysvinit dinit openrc; do
    assert_false "$init rejects the path ${bad@Q}" render mnn::backends::render_service_script "$init" nightly "$bad" alice
  done
  assert_false "launchd rejects the path ${bad@Q}" render mnn::backends::render_launchd nightly "$bad"
done

for name in 'Bad' 'a b' 'x;rm' '-x' ''; do
  assert_false "an invalid job name ${name@Q} is rejected" render mnn::backends::render_service_script runit "$name" /usr/bin/mnn
done

assert_false "an unknown init system is rejected" render mnn::backends::render_service_script upstart nightly /usr/bin/mnn

test_finish
