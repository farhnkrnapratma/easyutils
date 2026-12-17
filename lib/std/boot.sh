# SPDX-FileCopyrightText: 2026 Farhan Kurnia Pratama
#
# SPDX-License-Identifier: MIT OR Apache-2.0

# shellcheck shell=bash
# Every tool sources this first. Everything up to the bash check is POSIX sh, so
# sh, dash and zsh print the message below instead of failing on bash syntax.
if [ -z "${BASH_VERSION:-}" ]; then
  printf '%s: bash 4.4 or newer is required; run it with bash, not sh or zsh\n' "${STD_TOOL:-easyutils}" >&2
  exit 1
fi
case ":$SHELLOPTS:" in
  *:posix:*)
    printf '%s: bash 4.4 or newer is required; run it with bash, not sh (bash in POSIX mode)\n' "${STD_TOOL:-easyutils}" >&2
    exit 1
    ;;
esac
if ((BASH_VERSINFO[0] < 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] < 4))); then
  for _eu_alt in /opt/homebrew/bin/bash /opt/local/bin/bash /usr/local/bin/bash; do
    if [ -x "$_eu_alt" ] && "$_eu_alt" -c '((BASH_VERSINFO[0] > 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] >= 4)))' 2> /dev/null; then
      exec "$_eu_alt" "$0" "$@"
    fi
  done
  printf '%s: bash 4.4 or newer is required (found %s)\n' "${STD_TOOL:-easyutils}" "$BASH_VERSION" >&2
  exit 1
fi
set -Eeuo pipefail

# shellcheck source=core.sh
source -- "$(dirname -- "${BASH_SOURCE[0]}")/core.sh"
