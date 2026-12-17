#!/usr/bin/env bash
set -uo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)
# shellcheck source=../lib/assert.sh
source -- "$ROOT/tests/lib/assert.sh"

mnn_usage=$(bash "$ROOT/bin/mnn" --help)
rnm_usage=$(bash "$ROOT/bin/rnm" --help)

MNN_MAN=$(sed -e 's/\\-/-/g' "$ROOT/share/man/man1/mnn.1")
RNM_MAN=$(sed -e 's/\\-/-/g' "$ROOT/share/man/man1/rnm.1")

flags_of()
{
  printf '%s\n' "$1" | grep -oE '(^|[ ,])--?[A-Za-z][A-Za-z0-9-]*' | sed -E 's/^[ ,]//'
}

while IFS= read -r flag; do
  case $flag in -h | --help | -V | --version) continue ;; esac
  assert_contains "$flag" "$MNN_MAN" "mnn man documents $flag"
  assert_true "mnn bash completion knows $flag" grep -qF -- "$flag" "$ROOT/share/completions/bash/mnn"
done < <(flags_of "$mnn_usage" | sort -u)

while IFS= read -r flag; do
  case $flag in -h | --help | -V | --version) continue ;; esac
  assert_contains "$flag" "$RNM_MAN" "rnm man documents $flag"
  assert_true "rnm bash completion knows $flag" grep -qF -- "$flag" "$ROOT/share/completions/bash/rnm"
done < <(flags_of "$rnm_usage" | sort -u)

run_usage=$(sed -n '/^usage()/,/^}/p' "$ROOT/bin/run")
RUN_MAN=$(sed -e 's/\\-/-/g' "$ROOT/share/man/man1/run.1")
while IFS= read -r flag; do
  case $flag in -h | --help | -V | --version) continue ;; esac
  assert_contains "$flag" "$RUN_MAN" "run man documents $flag"
  assert_true "run bash completion knows $flag" grep -qF -- "$flag" "$ROOT/share/completions/bash/run"
done < <(flags_of "$run_usage" | sort -u)
assert_contains "core.log" "$RUN_MAN" "run man documents core.log"
assert_contains "core.on_error" "$RUN_MAN" "run man documents core.on_error"
assert_false "run man no longer presents disable-log as the setting" grep -q '^\.B disable-log$' "$ROOT/share/man/man1/run.1"

registry=$(bash -c 'source "'"$ROOT"'/lib/std/core.sh"; std::core::import term log cli fs proc lock xdg; source "'"$ROOT"'/lib/std/core.sh"; std::core::import toml; source "'"$ROOT"'/lib/std/core.sh"; std::core::import mnn/targets; mnn::targets::register_all; printf "%s\n" "${MNN_ORDER[@]}"')
while IFS= read -r target; do
  [[ -n $target ]] || continue
  assert_true "mnn man lists target $target" grep -qF -- "$target" "$ROOT/share/man/man1/mnn.1"
  assert_true "mnn bash completion lists target $target" grep -qF -- "$target" "$ROOT/share/completions/bash/mnn"
  assert_true "mnn fish completion lists target $target" grep -qF -- "$target" "$ROOT/share/completions/fish/mnn.fish"
  assert_true "mnn nushell completion lists target $target" grep -qF -- "$target" "$ROOT/share/completions/nu/mnn.nu"
  assert_true "mnn zsh completion lists target $target" grep -qF -- "$target" "$ROOT/share/completions/zsh/_mnn"
done <<< "$registry"

assert_false "mnn man omits stale Flatpak target" grep -qF -- flatpak_system "$ROOT/share/man/man1/mnn.1"
for completion in bash/mnn fish/mnn.fish nu/mnn.nu; do
  assert_true "mnn ${completion%%/*} completion exists" test -f "$ROOT/share/completions/$completion"
  assert_false "mnn ${completion%%/*} completion omits stale Flatpak target" \
    grep -qF -- flatpak_system "$ROOT/share/completions/$completion"
done
assert_false "mnn zsh completion omits stale Flatpak target" \
  grep -qF -- flatpak_system "$ROOT/share/completions/zsh/_mnn"

hop_usage=$(bash "$ROOT/bin/hop" --help)
HOP_MAN=$(sed -e 's/\\-/-/g' "$ROOT/share/man/man1/hop.1")
while IFS= read -r flag; do
  case $flag in -h | --help | -V | --version) continue ;; esac
  assert_contains "$flag" "$HOP_MAN" "hop man documents $flag"
  for completion in bash/hop zsh/_hop fish/hop.fish nu/hop.nu; do
    assert_true "hop ${completion%%/*} completion knows $flag" grep -qF -- "${flag#--}" "$ROOT/share/completions/$completion"
  done
done < <(flags_of "$hop_usage" | sort -u)
for word in keys help check init switch; do
  assert_contains "$word" "$HOP_MAN" "hop man documents $word"
  assert_true "hop bash completion knows $word" grep -qw -- "$word" "$ROOT/share/completions/bash/hop"
done

assert_false "no stale rnm rollback script mention" grep -q 'rnm-rollback.sh' "$ROOT/bin/rnm"
assert_false "run man page no longer claims // comments" grep -q '^\.B //$' "$ROOT/share/man/man1/run.1"

test_finish
