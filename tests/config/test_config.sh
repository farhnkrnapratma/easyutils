#!/usr/bin/env bash
set -Eeuo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)
# shellcheck source=../lib/assert.sh
source -- "$ROOT/tests/lib/assert.sh"
# shellcheck source=../../lib/std/core.sh
source -- "$ROOT/lib/std/core.sh"
std::core::import config

WORK=$(mktemp -d "${TMPDIR:-/tmp}/cfgtest.XXXXXX")
trap 'rm -rf -- "$WORK"' EXIT

std::config::define schema int 1
std::config::define core.log bool true
std::config::define core.log_retention int 14
std::config::define core.on_error enum continue continue stop
std::config::define mnn.targets strarray auto
std::config::define mnn.parallel bool false
std::config::define mnn.target.*.enabled bool true
std::config::define job aot_placeholder ''
std::config::define job.*.name string ''
std::config::define job.*.dates duration daily
std::config::alias disable-log core.log 1

write()
{
  printf '%s\n' "$1" > "$WORK/c.toml"
}
load()
{
  std::config::load "$WORK/c.toml"
}
val()
{
  local out=
  std::config::get out "$1" > /dev/null && printf '%s' "$out"
}

write $'schema = 1\n[core]\nlog = false'
assert_true "load valid file" load
assert_eq false "$(val core.log)" "file value overrides default"
assert_eq 14 "$(val core.log_retention)" "default used when key absent"
assert_eq continue "$(val core.on_error)" "enum default"
assert_eq auto "$(val mnn.targets)" "strarray default is string form"
assert_eq true "$(val mnn.target.cargo.enabled)" "wildcard default"

write $'schema = 1\n[core]\nlog = 1'
assert_false "integer where bool expected rejected" load
assert_contains "wrong type" "$CFG_ERROR" "error names the wrong type"

write $'schema = 1\n[core]\nlogg = true'
assert_false "unknown key rejected" load
assert_contains "unknown setting" "$CFG_ERROR" "error names the unknown key"

write $'schema = 1\n[core]\non_error = "panic"'
assert_false "enum value out of set rejected" load
assert_contains "must be one of" "$CFG_ERROR" "enum error lists choices"

write $'schema = 1\n[mnn]\ntargets = ["a", 2]'
assert_false "array element of wrong type rejected" load

write $'schema = 1\n[[job]]\nname = "x"\ndates = "6h"\n[[job]]\nname = "y"'
assert_true "array of tables with wildcard" load
assert_eq 6h "$(val job.0.dates)" "wildcard duration value at index 0"
assert_eq daily "$(val job.1.dates)" "wildcard default at index 1"

write $'schema = 1\n[[job]]\nname = "x"\ndates = 3.5'
assert_false "float duration rejected" load

write $'schema = 1\ndisable-log = true'
assert_true "deprecated alias loads" load
assert_eq false "$(val core.log)" "legacy disable-log=true inverts to core.log=false"
assert_contains "deprecated" "${CFG_WARNINGS[0]}" "deprecation warning recorded"

write $'schema = 1\ndisable-log = "yes"'
assert_false "legacy string alias is not accepted silently" load

assert_true "duration parse minutes" std::config::duration_seconds 10min
assert_eq 600 "$_CFG_SECONDS" "10min is 600 seconds"
assert_true "duration parse days" std::config::duration_seconds 2d
assert_eq 172800 "$_CFG_SECONDS" "2d is 172800 seconds"
assert_false "duration rejects garbage" std::config::duration_seconds 10fortnights

# shellcheck disable=SC2034 # read by std::config
CFG_ENV_PREFIX=ZZTEST
write $'schema = 1'
load
_env_out=
std::config::get _env_out core.log_retention
assert_eq 14 "$_env_out" "file default used when environment variable is unset"
export ZZTEST_CORE_LOG_RETENTION=99
_env_out=
std::config::get _env_out core.log_retention
assert_eq 99 "$_env_out" "environment overrides file and default"
unset ZZTEST_CORE_LOG_RETENTION

test_finish
