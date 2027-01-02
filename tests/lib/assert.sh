# shellcheck shell=bash
export NOTIFY_DRY_RUN=1
TEST_FILE=${TEST_FILE:-${BASH_SOURCE[1]-unknown}}
TEST_PASS=0
TEST_FAIL=0

# The suite version, so tests follow lib/std/version.sh through a release.
# shellcheck disable=SC2034
EU_VERSION=$(sed -n 's/^EASYUTILS_VERSION=//p' "$(dirname -- "${BASH_SOURCE[0]}")/../../lib/std/version.sh")

_assert_report()
{
  local status=$1 label=$2 detail=$3
  if [[ $status == pass ]]; then
    TEST_PASS=$((TEST_PASS + 1))
  else
    TEST_FAIL=$((TEST_FAIL + 1))
    printf 'FAIL %s: %s\n  %s\n' "${TEST_FILE##*/}" "$label" "$detail" >&2
  fi
}

assert_eq()
{
  local want=$1 got=$2 label=${3:-assert_eq}
  if [[ $want == "$got" ]]; then
    _assert_report pass "$label" ""
  else
    _assert_report fail "$label" "want [$want] got [$got]"
  fi
}

assert_true()
{
  local label=$1
  shift
  if "$@"; then
    _assert_report pass "$label" ""
  else
    _assert_report fail "$label" "expected success: $*"
  fi
}

assert_false()
{
  local label=$1
  shift
  if "$@"; then
    _assert_report fail "$label" "expected failure: $*"
  else
    _assert_report pass "$label" ""
  fi
}

assert_contains()
{
  local needle=$1 hay=$2 label=${3:-assert_contains}
  if [[ $hay == *"$needle"* ]]; then
    _assert_report pass "$label" ""
  else
    _assert_report fail "$label" "want substring [$needle] in [$hay]"
  fi
}

test_finish()
{
  printf '%s: %d passed, %d failed\n' "${TEST_FILE##*/}" "$TEST_PASS" "$TEST_FAIL"
  ((TEST_FAIL == 0))
}
