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

# The cache of load_file: a hit skips parsing; text, schema and version changes
# and an unsafe or corrupt cache all parse the file again. A group-writable
# cache follows std::fs::shared_writable, which allows a private user group.
STD_TOOL=cfgtest
export XDG_STATE_HOME=$WORK/state
CACHE=$XDG_STATE_HOME/easyutils/cfgtest/config.cache
# cache_set NAME OFFSET VALUE: set the record OFFSET after the first NAME.
cache_set()
{
  local -a rec=()
  local i
  mapfile -d '' -t rec < "$CACHE"
  for ((i = 0; i < ${#rec[@]}; i++)); do
    if [[ ${rec[i]} == "$1" ]]; then
      rec[i + $2]=$3
      break
    fi
  done
  printf '%s\0' "${rec[@]}" > "$CACHE"
}
tamper()
{
  cache_set core.log 1 cached
}
cached_load()
{
  # shellcheck disable=SC2034 # read by std::config
  CFG_VAL=()
  std::config::load_file "$WORK/c.toml"
}
write $'schema = 1\n[core]\nlog = false'
cached_load
assert_true "load_file writes a cache" test -f "$CACHE"
assert_eq 600 "$(stat -c %a "$CACHE")" "the cache is private"
assert_eq false "$(val core.log)" "a miss parses the file"
tamper
cached_load
assert_eq cached "$(val core.log)" "a hit restores the cache without parsing"
# shellcheck disable=SC2034 # read by std::toml
TOML_TYPE=()
cached_load
_toml_type=
std::toml::type _toml_type core log
assert_eq boolean "$_toml_type" "a hit restores the TOML store too"
write $'schema = 1\n[core]\nlog = false\n'
cached_load
assert_eq false "$(val core.log)" "a change to the text parses again"
tamper
std::config::define core.extra bool false
cached_load
assert_eq false "$(val core.log)" "a change to the schema parses again"
tamper
# shellcheck disable=SC2034 # read by std::config
EASYUTILS_VERSION=0.0.0-test
cached_load
assert_eq false "$(val core.log)" "a new version parses again"
tamper
chmod o+w "$CACHE"
cached_load
assert_eq false "$(val core.log)" "an other-writable cache is ignored"
head -c 40 "$CACHE" > "$WORK/half" && cat "$WORK/half" > "$CACHE"
err=$(cached_load 2>&1)
assert_eq "" "$err" "a truncated cache is ignored quietly"
cached_load
assert_eq false "$(val core.log)" "a truncated cache falls back to parsing"
printf 'declare -gA CFG_VAL=([core.log]="cached"\n' > "$CACHE"
cached_load
assert_eq false "$(val core.log)" "a corrupt cache falls back to parsing"

# The cache is data: shell code in it is never run.
PWNED=$WORK/pwned
printf 'touch %q\n_CFG_CACHE_OK=1\n' "$PWNED" > "$CACHE"
cached_load
assert_false "a cache holding a command does not run it" test -e "$PWNED"
assert_eq false "$(val core.log)" "a cache holding a command falls back to parsing"
cached_load
cache_set core.log 1 "\$(touch $PWNED)\`touch $PWNED\`"
cached_load
assert_false "a value holding a command substitution does not run it" test -e "$PWNED"
assert_eq "\$(touch $PWNED)\`touch $PWNED\`" "$(val core.log)" "the value is restored as text"
cache_set CFG_VAL 2 "x\$(touch $PWNED)"
cached_load
assert_false "a key holding a command substitution does not run it" test -e "$PWNED"
cached_load
cache_set TOML_ORDER 2 "a[\$(touch $PWNED)]"
cached_load
assert_false "an indexed key holding a command is refused, not run" test -e "$PWNED"
assert_eq false "$(val core.log)" "a bad indexed key falls back to parsing"
cached_load
cache_set TOML_ORDER 2 08
err=$(cached_load 2>&1)
assert_eq "" "$err" "an octal-looking index is refused quietly"
cache_set CFG_VAL 2 ""
err=$(cached_load 2>&1)
assert_eq "" "$err" "an empty key is refused quietly"

test_finish
