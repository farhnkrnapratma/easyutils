#!/usr/bin/env bash

# SPDX-FileCopyrightText: 2026 Farhan Kurnia Pratama
#
# SPDX-License-Identifier: MIT OR Apache-2.0

# easyutils installer. Usage: curl -fsSL https://sh.fkp.my.id/easyutils/install.sh | bash
# It must stay bash 3.2 safe (stock macOS runs it before a newer bash exists), and
# everything runs from main at the very end, so a truncated download does nothing.

EU_REPO_URL=https://github.com/farhnkrnapratma/easyutils
EU_LATEST_URL=https://sh.fkp.my.id/easyutils/latest
EU_FINGERPRINT=440D2C6DF110AF257A97C26507723A92A04788B3
EU_TOOLS="run mnn rnm hop"

eu_key()
{
  cat << 'KEY'
-----BEGIN PGP PUBLIC KEY BLOCK-----

mDMEaN5JuxYJKwYBBAHaRw8BAQdAB1TlqzOaNrDPwnuSMCi1Z+xVTYzJwRvWfVUs
aOzo0JK0MUZhcmhhbiBLdXJuaWEgUHJhdGFtYSA8ZmFyaG5rcm5hcHJhdG1hQGdt
YWlsLmNvbT6IsgQTFgoAWhsUgAAAAAAEAA5tYW51MiwyLjUrMS4xMiwyLDICGwMF
CwkIBwICIgIGFQoJCAsCBBYCAwECHgcCF4AWIQREDSxt8RCvJXqXwmUHcjqSoEeI
swUCaeEQDAIZAQAKCRAHcjqSoEeIswTYAP9KweiR/NGQmJOC4FfuotIowe4xsyLM
gf37BrV69CD/twD/bbNRbIqTHCc/LOM76FLSlazdGkMcQWZ7JDUcb+4w1gS4OARo
3km7EgorBgEEAZdVAQUBAQdAPzfEZcZDY8L6SDnyZmYPYrpKFX0MEl1EtVSP7rMh
gx4DAQgHiHgEGBYKACAWIQREDSxt8RCvJXqXwmUHcjqSoEeIswUCaN5JuwIbDAAK
CRAHcjqSoEeIs+qMAQCVMwXPrVB+N+sd6Aeuy/M639OzdAbrpn0jaCKMmxUKTwD9
H25DDgCKqeeks+ujCj7kCNttt5AhS9yVsBaRevvBsQs=
=cryB
-----END PGP PUBLIC KEY BLOCK-----
KEY
}

eu_usage()
{
  cat << 'USAGE'
Usage: install.sh [COMMAND] [OPTIONS]

Install, update or remove easyutils (run, mnn, rnm, hop).

Commands:
  install     install a release (default)
  update      install the latest release when it is newer
  uninstall   remove easyutils; configuration and logs are kept
  purge       remove easyutils, its schedules, configuration and logs
  version     print the installed version

Options:
  --version VERSION     install VERSION (for example v0.1.0-alpha.20270104.1) instead of the latest
  --only TOOL[,TOOL]    install only these tools (run, mnn, rnm, hop)
  --exclude TOOL[,TOOL] install every tool except these
  --prefix DIR          install under DIR (default: ~/.local)
  --system              install under /usr/local (run as root)
  --from-file TARBALL   install a downloaded release; its checksum files must sit next to it
  --from-dir DIR        install from an unpacked release or a checkout, without verification
  --verify-signature    fail when gpg is missing instead of checking checksums only
  --force               reinstall the same version, and move files that block a link aside
  -n, --dry-run         print what would change
  -y, --yes             do not ask before purge
  -q, --quiet           print only errors
  -h, --help            show this help

The tool selection is remembered, so update and a plain reinstall keep it.
Pass the options after bash -s when piping: curl ... | bash -s -- --only run
USAGE
}

eu_log()
{
  [ "$EU_QUIET" = 1 ] || printf 'easyutils: %s\n' "$*" >&2
}

eu_warn()
{
  printf 'easyutils: warning: %s\n' "$*" >&2
}

eu_die()
{
  printf 'easyutils: error: %s\n' "$*" >&2
  exit 1
}

eu_usage_die()
{
  printf 'easyutils: error: %s (see install.sh --help)\n' "$*" >&2
  exit 2
}

eu_act()
{
  if [ "$EU_DRY_RUN" = 1 ]; then
    printf '[dry-run] %s\n' "$*" >&2
    return 0
  fi
  "$@"
}

eu_cleanup()
{
  if [ -n "$EU_TMP" ] && [ -d "$EU_TMP" ]; then
    rm -rf -- "$EU_TMP"
  fi
  if [ -n "$EU_LOCK" ]; then
    rmdir -- "$EU_LOCK" 2> /dev/null || true
  fi
}

eu_has()
{
  command -v "$1" > /dev/null 2>&1
}

eu_in_list()
{
  case " $2 " in
    *" $1 "*) return 0 ;;
  esac
  return 1
}

eu_parse_tools()
{
  local list=$1 tool out=
  for tool in $(printf '%s' "$list" | tr ',' ' '); do
    eu_in_list "$tool" "$EU_TOOLS" || eu_usage_die "unknown tool: $tool"
    eu_in_list "$tool" "$out" || out="$out $tool"
  done
  [ -n "$out" ] || eu_usage_die "no tool given"
  printf '%s' "${out# }"
}

eu_select_tools()
{
  local tool out='' saved=''
  if [ -n "$EU_ONLY" ]; then
    out=$EU_ONLY
  elif [ -n "$EU_EXCLUDE" ]; then
    for tool in $EU_TOOLS; do
      eu_in_list "$tool" "$EU_EXCLUDE" || out="$out $tool"
    done
    out=${out# }
  elif [ -f "$EU_BASE/TOOLS" ]; then
    # A tool that easyutils no longer ships (audit) drops out of the selection.
    read -r saved < "$EU_BASE/TOOLS" || true
    for tool in $saved; do
      if eu_in_list "$tool" "$EU_TOOLS"; then
        out="$out $tool"
      fi
    done
    out=${out# }
    [ -n "$out" ] || eu_usage_die "none of the installed tools is in this release; choose with --only"
  else
    out=$EU_TOOLS
  fi
  [ -n "$out" ] || eu_usage_die "--exclude leaves no tool to install"
  EU_SELECTED=$out
}

eu_normalize_version()
{
  local v=${1#v}
  # shortcut: legacy = any non-0.x; before the first >=1.0.0 release, detect legacy by an install marker, not by major.
  printf '%s' "$v" | grep -Eq '^0\.[0-9]+\.[0-9]+(-(alpha|beta|rc)\.[0-9]{8}\.[1-9][0-9]*)?$' || eu_die "invalid version: $1"
  printf '%s' "$v"
}

eu_fetch()
{
  local url=$1 out=$2
  if eu_has curl; then
    if [ -n "$EU_TEST_URL" ]; then
      curl -fsSL --retry 3 -o "$out" -- "$url"
    else
      curl --proto '=https' --tlsv1.2 -fsSL --retry 3 -o "$out" -- "$url"
    fi
  elif eu_has wget; then
    if [ -n "$EU_TEST_URL" ]; then
      wget -q -O "$out" -- "$url"
    else
      wget -q --https-only -O "$out" -- "$url"
    fi
  else
    eu_die "curl or wget is required"
  fi
}

eu_asset_url()
{
  if [ -n "$EU_TEST_URL" ]; then
    printf '%s/v%s/%s' "$EU_TEST_URL" "$1" "$2"
  else
    printf '%s/releases/download/v%s/%s' "$EU_REPO_URL" "$1" "$2"
  fi
}

eu_latest_version()
{
  local file=$EU_TMP/latest url=$EU_LATEST_URL
  [ -z "$EU_TEST_URL" ] || url=$EU_TEST_URL/latest
  eu_fetch "$url" "$file" || eu_die "cannot read the latest version from $url"
  eu_normalize_version "$(tr -d '[:space:]' < "$file")"
}

eu_sum_tool()
{
  case $1 in
    SHA512SUMS)
      if eu_has sha512sum; then
        echo sha512sum
      elif eu_has shasum; then
        echo 'shasum -a 512'
      fi
      ;;
    B2SUMS) eu_has b2sum && echo b2sum ;;
    SHA256SUMS)
      if eu_has sha256sum; then
        echo sha256sum
      elif eu_has shasum; then
        echo 'shasum -a 256'
      fi
      ;;
  esac
  return 0
}

eu_verify_signature()
{
  local sums=$1 sig=$1.asc home status
  if ! eu_has gpg; then
    [ "$EU_VERIFY_SIG" = 1 ] && eu_die "gpg is required by --verify-signature"
    eu_warn "gpg not found; checking checksums only"
    return 0
  fi
  [ -f "$sig" ] || eu_die "signature missing: ${sig##*/}"
  home=$EU_TMP/gnupg
  mkdir -m 700 -- "$home"
  if [ -n "$EU_TEST_KEY" ]; then
    gpg --homedir "$home" --batch --quiet --import < "$EU_TEST_KEY" 2> /dev/null
  else
    eu_key | gpg --homedir "$home" --batch --quiet --import 2> /dev/null
  fi
  status=$(gpg --homedir "$home" --batch --status-fd 1 --verify -- "$sig" "$sums" 2> /dev/null) || true
  gpgconf --homedir "$home" --kill all > /dev/null 2>&1 || true
  case $status in
    *"[GNUPG:] EXPKEYSIG "*) eu_die "the signing key has expired; download a newer installer" ;;
    *"[GNUPG:] REVKEYSIG "*) eu_die "the signing key was revoked" ;;
  esac
  printf '%s\n' "$status" | awk -v fpr="$EU_PIN" '$1 == "[GNUPG:]" && $2 == "VALIDSIG" && ($3 == fpr || $NF == fpr) { ok = 1 } END { exit !ok }' \
    || eu_die "bad signature on ${sums##*/}"
  eu_log "signature ok (${sums##*/}, key $EU_PIN)"
}

eu_verify_tarball()
{
  local dir=$1 name=$2 sums tool expected actual
  for sums in SHA512SUMS B2SUMS SHA256SUMS; do
    [ -f "$dir/$sums" ] || continue
    tool=$(eu_sum_tool "$sums")
    [ -n "$tool" ] || continue
    expected=$(awk -v n="$name" '$2 == n || $2 == "*" n { print $1; exit }' "$dir/$sums")
    [ -n "$expected" ] || eu_die "$name is not listed in $sums"
    eu_verify_signature "$dir/$sums"
    actual=$(cd -- "$dir" && $tool -- "$name" | awk '{ print $1 }')
    [ "$actual" = "$expected" ] || eu_die "checksum mismatch for $name ($sums)"
    eu_log "checksum ok ($sums)"
    return 0
  done
  eu_die "no usable checksum file (SHA512SUMS, B2SUMS or SHA256SUMS) and tool found"
}

eu_check_tarball()
{
  local tarball=$1 top=$2 bad
  bad=$(tar -tzf "$tarball" | awk -v top="$top/" 'substr($0, 1, length(top)) != top && $0 != substr(top, 1, length(top) - 1) || /(^|\/)\.\.(\/|$)/ || /^\// { print; exit }')
  [ -z "$bad" ] || eu_die "unexpected path in the release archive: $bad"
  bad=$(tar -tvzf "$tarball" | awk '$1 !~ /^[-d]/ { print; exit }')
  [ -z "$bad" ] || eu_die "the release archive contains a link or special file: $bad"
}

eu_download()
{
  local v=$1 dir=$EU_TMP/download name f
  name=easyutils-$v.tar.gz
  mkdir -p -- "$dir"
  eu_log "downloading easyutils $v"
  eu_fetch "$(eu_asset_url "$v" "$name")" "$dir/$name" || eu_die "cannot download $name"
  for f in SHA512SUMS SHA512SUMS.asc B2SUMS B2SUMS.asc SHA256SUMS SHA256SUMS.asc; do
    eu_fetch "$(eu_asset_url "$v" "$f")" "$dir/$f" 2> /dev/null || rm -f -- "$dir/$f"
  done
  EU_TARBALL=$dir/$name
}

eu_unpack()
{
  local tarball=$1 v=$2 dir
  eu_check_tarball "$tarball" "easyutils-$v"
  dir=$EU_TMP/unpack
  mkdir -p -- "$dir"
  tar -xzf "$tarball" -C "$dir" --no-same-owner --no-same-permissions 2> /dev/null \
    || tar -xzf "$tarball" -C "$dir" || eu_die "cannot unpack $tarball"
  EU_SRC=$dir/easyutils-$v
}

eu_tree_version()
{
  local file=$1/lib/std/version.sh v
  [ -f "$file" ] || eu_die "not an easyutils tree: $1"
  v=$(sed -n 's/^EASYUTILS_VERSION=\([0-9][0-9.a-z-]*\)$/\1/p' "$file")
  eu_normalize_version "$v"
}

eu_resolve_prefix()
{
  if [ "$EU_SYSTEM" = 1 ]; then
    [ -z "$EU_PREFIX" ] || eu_usage_die "--system and --prefix cannot be combined"
    EU_PREFIX=/usr/local
    [ "$(id -u)" = 0 ] || eu_die "--system needs root; run it with sudo"
  else
    [ -n "$EU_PREFIX" ] || EU_PREFIX=${HOME:?HOME is not set}/.local
    if [ "$(id -u)" = 0 ] && [ "$EU_COMMAND" != version ]; then
      eu_die "refusing to install into a user prefix as root; use --system"
    fi
  fi
  case $EU_PREFIX in
    /*) ;;
    *) eu_usage_die "--prefix must be an absolute path: $EU_PREFIX" ;;
  esac
  case $EU_PREFIX in
    / | *[[:cntrl:]]*) eu_usage_die "refusing prefix: $EU_PREFIX" ;;
  esac
  EU_PREFIX=${EU_PREFIX%/}
  EU_BASE=$EU_PREFIX/share/easyutils
}

eu_check_bash()
{
  local bash
  for bash in "$(command -v bash 2> /dev/null)" /opt/homebrew/bin/bash /opt/local/bin/bash /usr/local/bin/bash; do
    [ -n "$bash" ] && [ -x "$bash" ] || continue
    if "$bash" -c '((BASH_VERSINFO[0] > 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] >= 4)))' 2> /dev/null; then
      return 0
    fi
  done
  eu_die "easyutils needs bash 4.4 or newer (macOS: brew install bash)"
}

eu_check_deps()
{
  local cmd
  case $(uname -s) in
    Linux | Darwin) ;;
    *) eu_warn "untested system: $(uname -s)" ;;
  esac
  for cmd in tar gzip mktemp awk sed grep ln; do
    eu_has "$cmd" || eu_die "required command not found: $cmd"
  done
  eu_check_bash
}

eu_lock()
{
  [ -z "$EU_LOCK" ] || return 0
  eu_act mkdir -p -- "$EU_BASE"
  [ "$EU_DRY_RUN" = 1 ] && return 0
  [ ! -L "$EU_BASE" ] || eu_die "refusing a symlinked install directory: $EU_BASE"
  mkdir -- "$EU_BASE/.lock" 2> /dev/null || eu_die "another installer is running (remove $EU_BASE/.lock if not)"
  EU_LOCK=$EU_BASE/.lock
}

eu_link_pairs()
{
  local tool
  for tool in $EU_SELECTED; do
    printf '%s\t%s\n' "bin/$tool" "$EU_PREFIX/bin/$tool"
    printf '%s\t%s\n' "share/man/man1/$tool.1" "$EU_PREFIX/share/man/man1/$tool.1"
    printf '%s\t%s\n' "share/completions/bash/$tool" "$EU_PREFIX/share/bash-completion/completions/$tool"
    printf '%s\t%s\n' "share/completions/zsh/_$tool" "$EU_PREFIX/share/zsh/site-functions/_$tool"
    printf '%s\t%s\n' "share/completions/fish/$tool.fish" "$EU_PREFIX/share/fish/vendor_completions.d/$tool.fish"
  done
  printf '%s\t%s\n' "share/man/man1/easyutils.1" "$EU_PREFIX/share/man/man1/easyutils.1"
}

eu_ours()
{
  local target
  [ -L "$1" ] || return 1
  target=$(readlink -- "$1")
  case $target in
    "$EU_BASE"/*) return 0 ;;
  esac
  return 1
}

eu_unlink_one()
{
  if eu_ours "$1"; then
    eu_act rm -f -- "$1"
    [ "$EU_DRY_RUN" = 1 ] || rmdir -p -- "${1%/*}" 2> /dev/null || true
  fi
}

eu_unlink_all()
{
  local path
  [ -f "$EU_BASE/MANIFEST" ] || return 0
  while IFS= read -r path; do
    [ -n "$path" ] || continue
    eu_unlink_one "$path"
  done < "$EU_BASE/MANIFEST"
}

# Replaces a link by renaming a new one over it, so the path never goes missing.
eu_replace_link()
{
  local target=$1 path=$2 tmp=${2%/*}/.${2##*/}.$$
  if [ "$EU_DRY_RUN" = 1 ]; then
    eu_act ln -sfn -- "$target" "$path"
    return 0
  fi
  rm -f -- "$tmp"
  ln -s -- "$target" "$tmp" || eu_die "cannot create $path"
  mv -Tf -- "$tmp" "$path" 2> /dev/null || mv -hf -- "$tmp" "$path" 2> /dev/null || true
  if [ -L "$tmp" ]; then
    # shortcut: OpenBSD mv has neither -T nor -h, so the link is briefly missing between rm and mv.
    rm -f -- "$path"
    mv -f -- "$tmp" "$path" || eu_die "cannot replace $path"
  fi
}

eu_link_all()
{
  local src dest target path manifest=$EU_TMP/MANIFEST
  : > "$manifest"
  while IFS="$(printf '\t')" read -r src dest; do
    target=$EU_BASE/current/$src
    [ -e "$target" ] || continue
    if [ -e "$dest" ] || [ -L "$dest" ]; then
      if ! eu_ours "$dest"; then
        if [ "$EU_FORCE" = 1 ]; then
          eu_act mkdir -p -- "$EU_BASE/backup"
          eu_act mv -f -- "$dest" "$EU_BASE/backup/${dest##*/}"
          eu_warn "moved $dest to $EU_BASE/backup/"
        else
          eu_die "$dest exists and is not from easyutils; move it away or use --force"
        fi
      fi
    fi
    eu_act mkdir -p -- "${dest%/*}"
    if [ ! -L "$dest" ] || [ "$(readlink -- "$dest")" != "$target" ]; then
      eu_replace_link "$target" "$dest"
    fi
    printf '%s\n' "$dest" >> "$manifest"
  done << EOF
$(eu_link_pairs)
EOF
  if [ -f "$EU_BASE/MANIFEST" ]; then
    while IFS= read -r path; do
      [ -n "$path" ] || continue
      grep -Fqx -- "$path" "$manifest" || eu_unlink_one "$path"
    done < "$EU_BASE/MANIFEST"
  fi
  eu_act cp -- "$manifest" "$EU_BASE/MANIFEST"
}

eu_current_dir()
{
  local target
  [ -L "$EU_BASE/current" ] || return 1
  target=$(readlink -- "$EU_BASE/current")
  printf '%s' "${target##*/}"
}

# A reinstall of the same version lives in VERSION+PID, so the version is the part before +.
eu_current_version()
{
  local dir
  dir=$(eu_current_dir) || return 1
  printf '%s' "${dir%%+*}"
}

eu_switch_current()
{
  eu_replace_link "versions/$1" "$EU_BASE/current"
}

eu_smoke()
{
  local tool=${EU_SELECTED%% *} out
  out=$("$EU_BASE/current/bin/$tool" --version 2> /dev/null) || return 1
  [ "$out" = "$tool (easyutils) $1" ]
}

eu_prune_versions()
{
  local keep_a=$1 keep_b=$2 dir name
  for dir in "$EU_BASE"/versions/*; do
    [ -d "$dir" ] || continue
    name=${dir##*/}
    [ "$name" = "$keep_a" ] || [ "$name" = "$keep_b" ] || eu_act rm -rf -- "$dir"
  done
}

eu_legacy_check()
{
  local data=${XDG_DATA_HOME:-$HOME/.local/share}
  [ "$EU_SYSTEM" = 1 ] && return 0
  [ -d "$data/archive-tools/lib" ] || return 0
  if [ "$EU_FORCE" = 1 ]; then
    eu_act mkdir -p -- "$EU_BASE/backup"
    eu_act mv -f -- "$data/archive-tools" "$EU_BASE/backup/archive-tools"
    eu_act rm -f -- "$data/run/source"
    eu_warn "moved the old archive-tools library to $EU_BASE/backup/"
  else
    eu_warn "an old archive-tools install was found; rerun with --force to replace its run, mnn and rnm"
  fi
}

eu_install_tree()
{
  local src=$1 v=$2 previous prev_dir dir keep
  previous=$(eu_current_version || true)
  prev_dir=$(eu_current_dir || true)
  if [ "$previous" = "$v" ] && [ "$EU_FORCE" != 1 ] && [ -f "$EU_BASE/TOOLS" ] && [ "$(cat -- "$EU_BASE/TOOLS")" = "$EU_SELECTED" ]; then
    eu_log "easyutils $v is already installed ($EU_SELECTED)"
    return 0
  fi
  dir=$prev_dir
  eu_act mkdir -p -- "$EU_BASE/versions"
  if [ "$previous" != "$v" ] || [ ! -d "$EU_BASE/versions/$prev_dir" ] || [ "$EU_FORCE" = 1 ]; then
    eu_act rm -rf -- "$EU_BASE/versions/.staging"
    eu_act mkdir -p -- "$EU_BASE/versions/.staging"
    eu_act cp -R -- "$src/bin" "$src/lib" "$src/share" "$EU_BASE/versions/.staging/"
    eu_act cp -- "$src/install.sh" "$EU_BASE/versions/.staging/install.sh"
    # current must keep pointing at a complete tree, so a same-version reinstall gets a new folder.
    dir=$v
    if [ "$previous" = "$v" ]; then
      dir=$v+$$
      [ "$dir" != "$prev_dir" ] || dir=$v+$$.1
    fi
    eu_act rm -rf -- "$EU_BASE/versions/$dir"
    eu_act mv -- "$EU_BASE/versions/.staging" "$EU_BASE/versions/$dir"
  fi
  eu_switch_current "$dir"
  if [ "$EU_DRY_RUN" != 1 ] && ! eu_smoke "$v"; then
    if [ -n "$prev_dir" ] && [ "$prev_dir" != "$dir" ] && [ -d "$EU_BASE/versions/$prev_dir" ]; then
      eu_switch_current "$prev_dir"
      eu_die "easyutils $v failed its self-test; kept $previous"
    fi
    eu_die "easyutils $v failed its self-test"
  fi
  eu_link_all
  [ "$EU_DRY_RUN" = 1 ] || printf '%s\n' "$EU_SELECTED" > "$EU_BASE/TOOLS"
  keep=$prev_dir
  [ "$previous" != "$v" ] || keep=
  eu_prune_versions "$dir" "$keep"
  eu_log "installed easyutils $v ($EU_SELECTED) under $EU_PREFIX"
  eu_hints
}

eu_hints()
{
  [ "$EU_QUIET" = 1 ] && return 0
  case ":$PATH:" in
    *":$EU_PREFIX/bin:"*) ;;
    *) eu_log "add $EU_PREFIX/bin to PATH, for example: export PATH=\"$EU_PREFIX/bin:\$PATH\"" ;;
  esac
  if eu_has zsh; then
    eu_log "zsh: add $EU_PREFIX/share/zsh/site-functions to fpath if completions are missing"
  fi
  if eu_has nu; then
    eu_log "nushell: source $EU_BASE/current/share/completions/nu/<tool>.nu in your config"
  fi
}

eu_older()
{
  printf '%s %s\n' "$1" "$2" | awk '
    function key(v, a, n, r) {
      n = split(v, a, /[.-]/)
      r = n < 5 ? 3 : a[4] == "alpha" ? 0 : a[4] == "beta" ? 1 : 2
      return sprintf("%09d%09d%09d%d%09d%09d", a[1], a[2], a[3], r, n < 5 ? 0 : a[5], n < 6 ? 0 : a[6])
    }
    { exit !(key($1) < key($2)) }'
}

# shortcut: legacy = any non-0.x; before the first >=1.0.0 release, detect legacy by an install marker, not by major.
eu_legacy()
{
  case $1 in
    0.*) return 1 ;;
  esac
  return 0
}

eu_check_system_prefix()
{
  local dir owner mode
  for dir in "$EU_PREFIX" "$EU_PREFIX/bin" "$EU_PREFIX/share" "$EU_PREFIX/share/man" "$EU_PREFIX/share/man/man1"; do
    [ -e "$dir" ] || continue
    [ ! -L "$dir" ] || eu_die "refusing a symlinked system directory: $dir"
    owner=$(stat -c %u -- "$dir" 2> /dev/null || stat -f %u -- "$dir")
    mode=$(stat -c %a -- "$dir" 2> /dev/null || stat -f %Lp -- "$dir")
    [ "$owner" = 0 ] || eu_die "$dir is not owned by root; a system install would trust its owner"
    [ $((0$mode & 022)) = 0 ] || eu_die "$dir is writable by group or others"
  done
}

eu_do_install()
{
  local v src current
  eu_check_deps
  eu_select_tools
  if [ -n "$EU_FROM_DIR" ]; then
    src=$(cd -P -- "$EU_FROM_DIR" && pwd) || eu_die "not a directory: $EU_FROM_DIR"
    v=$(eu_tree_version "$src")
  else
    if [ -n "$EU_FROM_FILE" ]; then
      [ -f "$EU_FROM_FILE" ] || eu_die "not a file: $EU_FROM_FILE"
      EU_TARBALL=$(cd -P -- "$(dirname -- "$EU_FROM_FILE")" && pwd)/${EU_FROM_FILE##*/}
      case ${EU_TARBALL##*/} in
        easyutils-*.tar.gz) v=${EU_TARBALL##*/easyutils-} v=$(eu_normalize_version "${v%.tar.gz}") ;;
        *) eu_die "expected a file named easyutils-VERSION.tar.gz" ;;
      esac
    else
      if [ -n "$EU_VERSION" ]; then
        v=$(eu_normalize_version "$EU_VERSION")
      else
        v=$(eu_latest_version)
      fi
      if [ "$EU_COMMAND" = update ] && [ -z "$EU_VERSION" ]; then
        current=$(eu_current_version || true)
        if [ "$current" = "$v" ] && ! eu_legacy "$current" && [ "$EU_FORCE" != 1 ] && [ -z "$EU_ONLY$EU_EXCLUDE" ]; then
          eu_log "easyutils $v is already the latest"
          return 0
        fi
        if [ -n "$current" ] && ! eu_legacy "$current" && eu_older "$v" "$current"; then
          eu_die "the latest release $v is older than the installed $current; pass --version to downgrade"
        fi
      fi
      eu_download "$v"
    fi
    eu_verify_tarball "$(dirname -- "$EU_TARBALL")" "${EU_TARBALL##*/}"
    eu_unpack "$EU_TARBALL" "$v"
    src=$EU_SRC
    [ "$(eu_tree_version "$src")" = "$v" ] || eu_die "the archive does not contain version $v"
  fi
  [ "$EU_SYSTEM" != 1 ] || eu_check_system_prefix
  eu_lock
  eu_legacy_check
  eu_install_tree "$src" "$v"
}

eu_do_uninstall()
{
  local v
  v=$(eu_current_version || true)
  if [ ! -d "$EU_BASE" ]; then
    eu_log "easyutils is not installed under $EU_PREFIX"
    return 0
  fi
  case $EU_BASE in
    */share/easyutils) ;;
    *) eu_die "refusing to remove $EU_BASE" ;;
  esac
  [ ! -L "$EU_BASE" ] || eu_die "refusing a symlinked install directory: $EU_BASE"
  eu_lock
  eu_unlink_all
  eu_act rm -f -- "$EU_BASE/current" "$EU_BASE/MANIFEST" "$EU_BASE/TOOLS"
  eu_act rm -rf -- "$EU_BASE/versions"
  if [ -d "$EU_BASE/backup" ]; then
    eu_warn "kept files moved aside earlier in $EU_BASE/backup"
  else
    if [ "$EU_DRY_RUN" = 1 ]; then
      eu_act rmdir -- "$EU_BASE"
    else
      rmdir -- "$EU_LOCK" && EU_LOCK=
      # Another installer may take the lock between the two rmdirs; its directory stays.
      rmdir -- "$EU_BASE" 2> /dev/null || eu_warn "another installer started; kept $EU_BASE"
      rmdir -- "$EU_PREFIX/share" 2> /dev/null || true
    fi
  fi
  eu_log "removed easyutils ${v:-}"
}

eu_do_purge()
{
  local answer dir
  if [ "$EU_YES" != 1 ] && [ "$EU_DRY_RUN" != 1 ]; then
    # /dev/tty can be readable yet fail to open when there is no controlling terminal.
    (: < /dev/tty) 2> /dev/null || eu_die "purge removes configuration and logs; pass -y to confirm without a terminal"
    printf 'Remove easyutils with its schedules, configuration and logs? [y/N] ' > /dev/tty
    read -r answer < /dev/tty || answer=
    case $answer in
      y | Y | yes | YES) ;;
      *) eu_die "nothing removed" ;;
    esac
  fi
  if [ -x "$EU_BASE/current/bin/mnn" ] && [ "$EU_SYSTEM" != 1 ]; then
    # Lock first so a purge that meets a running installer keeps its schedules.
    eu_lock
    eu_act "$EU_BASE/current/bin/mnn" schedule remove > /dev/null 2>&1 || true
  fi
  eu_do_uninstall
  [ "$EU_SYSTEM" = 1 ] && return 0
  for dir in "${XDG_CONFIG_HOME:-$HOME/.config}/easyutils" "${XDG_STATE_HOME:-$HOME/.local/state}/easyutils" "${XDG_CACHE_HOME:-$HOME/.cache}/easyutils"; do
    case $dir in
      /*/easyutils) ;;
      *) eu_die "refusing to remove $dir" ;;
    esac
    if [ -d "$dir" ] && [ ! -L "$dir" ]; then
      eu_act rm -rf -- "$dir"
    fi
  done
  eu_log "removed easyutils configuration, state and cache"
}

eu_parse_args()
{
  while [ $# -gt 0 ]; do
    case $1 in
      install | update | uninstall | purge | version)
        [ -z "$EU_COMMAND" ] || eu_usage_die "only one command may be given"
        EU_COMMAND=$1
        ;;
      --version)
        [ $# -gt 1 ] || eu_usage_die "--version needs a value"
        EU_VERSION=$2
        shift
        ;;
      --only)
        [ $# -gt 1 ] || eu_usage_die "--only needs a tool list"
        EU_ONLY=$(eu_parse_tools "$2") || exit $?
        shift
        ;;
      --exclude)
        [ $# -gt 1 ] || eu_usage_die "--exclude needs a tool list"
        EU_EXCLUDE=$(eu_parse_tools "$2") || exit $?
        shift
        ;;
      --prefix)
        [ $# -gt 1 ] || eu_usage_die "--prefix needs a directory"
        EU_PREFIX=$2
        shift
        ;;
      --system) EU_SYSTEM=1 ;;
      --from-file)
        [ $# -gt 1 ] || eu_usage_die "--from-file needs a file"
        EU_FROM_FILE=$2
        shift
        ;;
      --from-dir)
        [ $# -gt 1 ] || eu_usage_die "--from-dir needs a directory"
        EU_FROM_DIR=$2
        shift
        ;;
      --verify-signature) EU_VERIFY_SIG=1 ;;
      --force) EU_FORCE=1 ;;
      -n | --dry-run) EU_DRY_RUN=1 ;;
      -y | --yes) EU_YES=1 ;;
      -q | --quiet) EU_QUIET=1 ;;
      -h | --help)
        eu_usage
        exit 0
        ;;
      *) eu_usage_die "unknown argument: $1" ;;
    esac
    shift
  done
  [ -n "$EU_COMMAND" ] || EU_COMMAND=install
  [ -z "$EU_ONLY" ] || [ -z "$EU_EXCLUDE" ] || eu_usage_die "--only and --exclude cannot be combined"
  [ -z "$EU_FROM_FILE" ] || [ -z "$EU_FROM_DIR" ] || eu_usage_die "--from-file and --from-dir cannot be combined"
}

eu_test_hooks()
{
  EU_TEST_URL=${EASYUTILS_TEST_URL-}
  EU_TEST_KEY=${EASYUTILS_TEST_KEY-}
  EU_PIN=$EU_FINGERPRINT
  if [ -n "$EU_TEST_URL" ]; then
    printf '%s' "$EU_TEST_URL" | grep -Eq '^http://127\.0\.0\.1:[0-9]+$' \
      || eu_die "EASYUTILS_TEST_URL must be http://127.0.0.1:PORT"
  fi
  if [ -n "$EU_TEST_KEY" ]; then
    [ -n "$EU_TEST_URL" ] || eu_die "EASYUTILS_TEST_KEY needs EASYUTILS_TEST_URL"
    EU_PIN=${EASYUTILS_TEST_FINGERPRINT:?EASYUTILS_TEST_KEY needs EASYUTILS_TEST_FINGERPRINT}
  fi
}

main()
{
  set -eu
  umask 022
  EU_COMMAND=''
  EU_VERSION=''
  EU_ONLY=''
  EU_EXCLUDE=''
  EU_PREFIX=''
  EU_SYSTEM=0
  EU_FROM_FILE=''
  EU_FROM_DIR=''
  EU_VERIFY_SIG=0
  EU_FORCE=0
  EU_DRY_RUN=0
  EU_YES=0
  EU_QUIET=0
  EU_TMP=''
  EU_LOCK=''
  EU_SELECTED=''
  EU_TARBALL=''
  EU_SRC=''
  EU_BASE=''
  eu_parse_args "$@"
  eu_test_hooks
  eu_resolve_prefix
  EU_TMP=$(mktemp -d "${TMPDIR:-/tmp}/easyutils.XXXXXX") || eu_die "cannot create a temporary directory"
  trap eu_cleanup EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
  case $EU_COMMAND in
    install | update) eu_do_install ;;
    uninstall) eu_do_uninstall ;;
    purge) eu_do_purge ;;
    version)
      if v=$(eu_current_version); then
        printf '%s (%s)\n' "$v" "$(cat -- "$EU_BASE/TOOLS" 2> /dev/null || printf 'unknown tools')"
      else
        eu_die "easyutils is not installed under $EU_PREFIX"
      fi
      ;;
  esac
}

main "$@"
