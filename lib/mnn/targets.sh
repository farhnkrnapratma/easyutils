# SPDX-FileCopyrightText: 2026 Farhan Kurnia Pratama
#
# SPDX-License-Identifier: MIT OR Apache-2.0

# shellcheck shell=bash
# shellcheck disable=SC2034
[[ ${_MNN_TARGETS_LOADED-} == 1 ]] && return 0
_MNN_TARGETS_LOADED=1
std::core::import log

declare -gA MNN_GROUP=()
declare -gA MNN_SIM=()
declare -gA MNN_CUSTOM=()
declare -gA MNN_SCOPE=()
declare -gA MNN_OS=()
declare -gA MNN_DETECT=()
declare -ga MNN_ORDER=()
declare -ga MNN_STEPS=()
declare -ga MNN_STEP_SCOPE=()
declare -ga MNN_SKIP_REASON=()
MNN_SEP=$'\x1f'

mnn::targets::reg()
{
  local name=$1 scope=$2 os=$3 detect=$4
  MNN_SCOPE[$name]=$scope
  MNN_OS[$name]=$os
  MNN_DETECT[$name]=$detect
  MNN_GROUP[$name]=$name
  MNN_ORDER+=("$name")
}

mnn::targets::group()
{
  MNN_GROUP[$1]=$2
}

mnn::targets::sim()
{
  local name=$1
  shift
  local IFS=$MNN_SEP
  MNN_SIM[$name]="$*"
}

mnn::targets::custom_register()
{
  local name=$1 detect=$2
  shift 2
  local IFS=$MNN_SEP
  MNN_SCOPE[$name]=user
  MNN_OS[$name]=any
  MNN_DETECT[$name]=$detect
  MNN_GROUP[$name]=$name
  MNN_CUSTOM[$name]="$*"
  MNN_ORDER+=("$name")
}

mnn::targets::step()
{
  local desc=$1 arg
  shift
  for arg; do
    case $arg in
      *$'\x1f'* | *$'\n'*)
        MNN_ERROR="argument contains a control separator: $arg"
        return 1
        ;;
    esac
  done
  local IFS=$MNN_SEP
  MNN_STEPS+=("$desc$MNN_SEP$*")
  MNN_STEP_SCOPE+=("")
}

mnn::targets::step_scoped()
{
  local scope=$1 index
  shift
  case $scope in
    user | sudo) ;;
    *)
      MNN_ERROR="invalid step scope: $scope"
      return 1
      ;;
  esac
  index=${#MNN_STEPS[@]}
  mnn::targets::step "$@" || return 1
  MNN_STEP_SCOPE[index]=$scope
}

mnn::targets::skip()
{
  MNN_SKIP_REASON+=("$1")
}

mnn::targets::detect_host()
{
  local uname_s
  uname_s=$(uname -s 2> /dev/null || echo unknown)
  case $uname_s in
    Linux)
      if [[ -n ${TERMUX_VERSION-} || ${PREFIX-} == */com.termux/* ]]; then
        MNN_HOST_OS=termux
      else
        MNN_HOST_OS=linux
      fi
      ;;
    Darwin) MNN_HOST_OS=darwin ;;
    FreeBSD) MNN_HOST_OS=freebsd ;;
    NetBSD) MNN_HOST_OS=netbsd ;;
    OpenBSD) MNN_HOST_OS=openbsd ;;
    MINGW* | MSYS* | CYGWIN*) MNN_HOST_OS=windows ;;
    *) MNN_HOST_OS=$uname_s ;;
  esac
}

_mnn_targets_trusted_dirs()
{
  if [[ $1 == sudo ]]; then
    _MNN_DIRS=(/usr/local/sbin /usr/local/bin /usr/sbin /usr/bin /sbin /bin /opt/local/bin /usr/pkg/bin)
  else
    _MNN_DIRS=()
  fi
}

_mnn_targets_owner_ok()
{
  local path=$1 scope=$2 owner mode
  owner=$(stat -L -c '%u' -- "$path" 2> /dev/null || stat -L -f '%u' -- "$path") || return 1
  mode=$(stat -L -c '%a' -- "$path" 2> /dev/null || stat -L -f '%Lp' -- "$path") || return 1
  if [[ $scope == sudo ]]; then
    [[ $owner == 0 ]] || return 1
  else
    [[ $owner == 0 || $owner == "$(id -u)" ]] || return 1
  fi
  ((8#$mode & 022)) && return 1
  return 0
}

mnn::targets::resolve()
{
  local name=$1 cmd=$2 dir path scope
  scope=${3-${MNN_SCOPE[$name]-}}
  _MNN_RESOLVED=
  if [[ $scope == sudo ]]; then
    _mnn_targets_trusted_dirs sudo
    for dir in "${_MNN_DIRS[@]}"; do
      path=$dir/$cmd
      if [[ -f $path && -x $path ]] && _mnn_targets_owner_ok "$path" sudo; then
        _MNN_RESOLVED=$path
        return 0
      fi
    done
    return 1
  fi
  path=$(command -v -- "$cmd" 2> /dev/null) || return 1
  [[ $path == /* ]] || return 1
  _mnn_targets_owner_ok "$path" user || return 1
  _MNN_RESOLVED=$path
  return 0
}

mnn::targets::available()
{
  local name=$1 cmd
  for cmd in ${MNN_DETECT[$name]}; do
    if mnn::targets::resolve "$name" "$cmd"; then
      _MNN_CMD=$cmd
      return 0
    fi
  done
  return 1
}

mnn::targets::find_elevator()
{
  local name=$1 cmd
  for cmd in sudo doas; do
    if mnn::targets::resolve "$name" "$cmd" sudo; then
      return 0
    fi
  done
  _MNN_RESOLVED=
  return 1
}

_mnn_targets_updates_warn()
{
  if declare -F std::log::warn > /dev/null; then
    std::log::warn "$1"
  else
    printf 'warning: %s\n' "$1" >&2
  fi
}

_mnn_targets_updates_note()
{
  if declare -F std::log::info > /dev/null; then
    std::log::info "$1"
  else
    printf 'info: %s\n' "$1" >&2
  fi
}

# Call once per distinct step scope; flatpak needs separate user and sudo calls.
mnn::targets::updates_available()
{
  local name=$1 scope=$2 elevator=${3-} check_timeout=${4:-60} check_kind='' no_update_marker='' resolved_elevator='' status=0 output='' elevator_cmd='' lower_output='' line cargo_header=0 cargo_rows=0 cargo_updates=0
  local -a argv=() elevator_args=()
  [[ $check_timeout =~ ^[1-9][0-9]*$ ]] || check_timeout=60

  case $name in
    apt)
      argv=(apt-get -s -y upgrade)
      check_kind=apt
      ;;
    dnf)
      argv=(dnf check-update)
      check_kind=status
      ;;
    yum)
      argv=(yum check-update)
      check_kind=status
      ;;
    zypper)
      argv=(zypper --non-interactive list-updates)
      check_kind=marker
      no_update_marker='No updates found.'
      ;;
    pacman | msys2)
      argv=(pacman -Qu)
      check_kind=empty
      ;;
    apk)
      argv=(apk version -l '<')
      check_kind=empty
      ;;
    xbps)
      argv=(xbps-install -Mun)
      check_kind=empty
      ;;
    eopkg)
      argv=(eopkg list-upgrades)
      check_kind=empty
      ;;
    pkgin)
      argv=(pkgin -n full-upgrade)
      check_kind=empty
      ;;
    pkg_freebsd)
      argv=(pkg upgrade -n)
      check_kind=marker
      no_update_marker='Your packages are up to date.'
      ;;
    pkg_add)
      argv=(pkg_add -n -u)
      check_kind=empty
      ;;
    pkg_termux)
      argv=(apt list --upgradable)
      check_kind=apt_list
      ;;
    flatpak)
      case $scope in
        user) argv=(flatpak remote-ls --user --updates --columns=application) ;;
        sudo) argv=(flatpak remote-ls --system --updates --columns=application) ;;
        *) return 0 ;;
      esac
      check_kind=empty
      ;;
    snap)
      argv=(snap refresh --list)
      check_kind=snap
      ;;
    port)
      argv=(port outdated)
      check_kind=empty
      ;;
    brew)
      argv=(brew outdated)
      check_kind=empty
      ;;
    pnpm)
      argv=(pnpm outdated -g)
      check_kind=empty
      ;;
    rustup)
      argv=(rustup check)
      check_kind=rustup
      ;;
    emerge)
      argv=(emerge --pretend --update --deep --newuse @world)
      check_kind=marker
      no_update_marker='Nothing to do.'
      ;;
    uv)
      argv=(uv tool list --outdated)
      check_kind=outdated_list
      ;;
    pipx)
      argv=(pipx list --outdated --output json)
      check_kind=pipx_json
      ;;
    rpm_ostree)
      argv=(rpm-ostree upgrade --check)
      check_kind=marker
      no_update_marker='No upgrade available.'
      ;;
    cargo)
      argv=(cargo install-update -l)
      check_kind=cargo
      ;;
    conda)
      argv=(conda update --all --dry-run -y)
      check_kind=marker
      no_update_marker='All requested packages already installed.'
      ;;
    winget)
      argv=(winget upgrade)
      check_kind=marker
      no_update_marker='No applicable upgrade found.'
      ;;
    choco)
      argv=(choco outdated)
      check_kind=marker
      no_update_marker='0 package(s) are outdated.'
      ;;
    scoop)
      argv=(scoop status)
      check_kind=empty
      ;;
    npm)
      argv=(npm outdated --global --json)
      check_kind=npm
      ;;
    aur)
      if ! mnn::targets::available aur; then
        _mnn_targets_updates_warn "aur: no trusted AUR helper available for update check; proceeding with update"
        return 0
      fi
      argv=("$_MNN_CMD" -Qu)
      check_kind=empty
      ;;
    *)
      _mnn_targets_updates_note "$name: no reliable native update check; proceeding with update"
      return 0
      ;;
  esac

  case $scope in
    user | sudo) ;;
    *)
      _mnn_targets_updates_warn "$name: unsupported check scope '$scope'; proceeding with update"
      return 0
      ;;
  esac
  [[ -n ${MNN_SCOPE[$name]-} ]] || {
    _mnn_targets_updates_warn "$name: target is not registered; proceeding with update"
    return 0
  }
  if ! mnn::targets::resolve "$name" "${argv[0]}" "$scope"; then
    _mnn_targets_updates_warn "$name: trusted ${argv[0]} check command unavailable; proceeding with update"
    return 0
  fi
  argv[0]=$_MNN_RESOLVED

  if [[ $scope == sudo ]]; then
    if [[ -z $elevator ]]; then
      _mnn_targets_updates_warn "$name: no trusted elevator for privileged check; proceeding with update"
      return 0
    fi
    elevator_cmd=${elevator##*/}
    if [[ -z $elevator_cmd ]] || ! mnn::targets::resolve "$name" "$elevator_cmd" sudo; then
      _mnn_targets_updates_warn "$name: privileged check elevator is not trusted; proceeding with update"
      return 0
    fi
    resolved_elevator=$_MNN_RESOLVED
    if [[ $elevator == /* && $resolved_elevator != "$elevator" ]]; then
      _mnn_targets_updates_warn "$name: privileged check elevator path is not trusted; proceeding with update"
      return 0
    fi
    [[ ${_MNN_BACKGROUND:-0} == 1 ]] && elevator_args=(-n)
    if output=$(
      exec 9>&-
      LC_ALL=C timeout_cmd "$check_timeout" "$resolved_elevator" "${elevator_args[@]}" "${argv[@]}" 2>&1
    ); then
      status=0
    else
      status=$?
    fi
  else
    if output=$(
      exec 9>&-
      LC_ALL=C timeout_cmd "$check_timeout" "${argv[@]}" 2>&1
    ); then
      status=0
    else
      status=$?
    fi
  fi

  case $check_kind in
    status)
      if ((status == 0)); then
        if [[ -z $output ]] \
          || [[ $name == dnf && $output == "Last metadata expiration check:"* && $output != *$'\n'* ]]; then
          return 1
        fi
        _mnn_targets_updates_warn "$name: ambiguous update-check output; proceeding with update"
      elif ((status != 100)); then
        _mnn_targets_updates_warn "$name: update check failed (exit $status); proceeding with update"
      fi
      ;;
    apt)
      if ((status == 0)) \
        && [[ $output == *"0 upgraded, 0 newly installed, 0 to remove and 0 not upgraded."* ]]; then
        return 1
      fi
      _mnn_targets_updates_warn "$name: update check failed or was ambiguous; proceeding with update"
      ;;
    empty)
      if ((status == 0)) && [[ -z ${output//[[:space:]]/} ]]; then
        return 1
      fi
      if ((status != 0)); then
        _mnn_targets_updates_warn "$name: update check failed (exit $status); proceeding with update"
      else
        _mnn_targets_updates_warn "$name: update-check output was non-empty or ambiguous; proceeding with update"
      fi
      ;;
    snap)
      if ((status == 0)) && [[ $output == "All snaps up to date." ]]; then
        return 1
      fi
      _mnn_targets_updates_warn "$name: update check failed or was ambiguous; proceeding with update"
      ;;
    npm)
      if ((status == 0)) && [[ $output == "{}" ]]; then
        return 1
      fi
      _mnn_targets_updates_warn "$name: update check failed or was ambiguous; proceeding with update"
      ;;
    marker)
      if ((status == 0)) && [[ $output == *"$no_update_marker"* ]] \
        && [[ $output != *"Update available"* ]] && [[ $output != *"upgradable"* ]]; then
        return 1
      fi
      _mnn_targets_updates_warn "$name: update check failed or was ambiguous; proceeding with update"
      ;;
    outdated_list)
      if ((status == 0)); then
        if [[ -z ${output//[[:space:]]/} || $output == "No tools installed" ]]; then
          return 1
        fi
        return 0
      fi
      _mnn_targets_updates_warn "$name: update check failed (exit $status); proceeding with update"
      ;;
    pipx_json)
      if ((status == 0)) \
        && [[ $output =~ \"status\"[[:space:]]*:[[:space:]]*\"success\" ]] \
        && [[ $output =~ \"errors\"[[:space:]]*:[[:space:]]*\[[[:space:]]*\] ]]; then
        if [[ $output =~ \"packages\"[[:space:]]*:[[:space:]]*\[[[:space:]]*\] ]]; then
          return 1
        fi
        if [[ $output =~ \"packages\"[[:space:]]*:[[:space:]]*\[ ]]; then
          return 0
        fi
      fi
      _mnn_targets_updates_warn "$name: update check failed or was ambiguous; proceeding with update"
      ;;
    cargo)
      if ((status == 0)) && [[ $output == *"All installed binaries are up to date"* ]]; then
        return 1
      fi
      if ((status == 0)); then
        while IFS= read -r line; do
          if [[ $line == *"Needs update"* ]]; then
            cargo_header=1
          elif ((cargo_header)); then
            if [[ $line =~ [[:space:]]Yes[[:space:]]*$ ]]; then
              cargo_updates=$((cargo_updates + 1))
              cargo_rows=$((cargo_rows + 1))
            elif [[ $line =~ [[:space:]]No[[:space:]]*$ ]]; then
              cargo_rows=$((cargo_rows + 1))
            fi
          fi
        done <<< "$output"
        if ((cargo_rows > 0)); then
          ((cargo_updates == 0)) && return 1
          return 0
        fi
      fi
      _mnn_targets_updates_warn "$name: update check failed or was ambiguous; proceeding with update"
      ;;
    rustup)
      if ((status == 0)); then
        lower_output=${output,,}
        if [[ -z ${lower_output//[[:space:]]/} ]] \
          || [[ $lower_output == *"up to date"* && $lower_output != *"update available"* ]]; then
          return 1
        fi
        [[ $lower_output == *"update available"* ]] && return 0
      fi
      _mnn_targets_updates_warn "$name: update check failed or was ambiguous; proceeding with update"
      ;;
    apt_list)
      local line has_updates=0
      if ((status == 0)); then
        while IFS= read -r line; do
          case $line in
            '' | Done | 'Listing...' | 'Listing... Done' | 'WARNING: apt does not have a stable CLI interface. Use with caution in scripts.')
              ;;
            *)
              has_updates=1
              ;;
          esac
        done <<< "$output"
        ((has_updates == 0)) && return 1
      fi
      _mnn_targets_updates_warn "$name: update check failed or was ambiguous; proceeding with update"
      ;;
  esac
  return 0
}

mnn::targets::os_matches()
{
  local name=$1 want
  want=${MNN_OS[$name]}
  [[ $want == any ]] && return 0
  [[ ,$want, == *,"$MNN_HOST_OS",* ]] && return 0
  [[ $MNN_HOST_OS == termux && ,$want, == *,linux,* ]] && return 0
  return 1
}

mnn::targets::apt_quiet()
{
  _MNN_APT_QUIET=()
  if [[ ${MNN_VERBOSE-0} != 1 ]]; then
    _MNN_APT_QUIET=(-qq)
  fi
}

mnn::targets::steps_apt()
{
  mnn::targets::apt_quiet
  mnn::targets::step "Updating apt package index" apt-get "${_MNN_APT_QUIET[@]}" update
  mnn::targets::step "Upgrading apt packages" DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a apt-get "${_MNN_APT_QUIET[@]}" -y upgrade
  mnn::targets::step "Removing obsolete apt packages" DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a apt-get "${_MNN_APT_QUIET[@]}" -y autoremove
}

mnn::targets::steps_dnf()
{
  mnn::targets::step "Upgrading dnf packages" dnf -y upgrade --refresh
  mnn::targets::step "Removing obsolete dnf packages" dnf -y autoremove
}

mnn::targets::steps_yum()
{
  mnn::targets::step "Updating yum packages" yum -y update
  mnn::targets::step "Removing obsolete yum packages" yum -y autoremove
}

mnn::targets::steps_zypper()
{
  mnn::targets::step "Refreshing zypper repositories" zypper --non-interactive refresh
  mnn::targets::step "Upgrading zypper packages" zypper --non-interactive update
}

mnn::targets::steps_pacman()
{
  mnn::targets::step "Upgrading pacman packages" pacman -Syu --noconfirm
}

mnn::targets::steps_apk()
{
  mnn::targets::step "Updating apk indexes" apk update
  mnn::targets::step "Upgrading apk packages" apk upgrade
}

mnn::targets::steps_xbps()
{
  mnn::targets::step "Synchronizing xbps repositories" xbps-install -S -y
  mnn::targets::step "Updating xbps itself" xbps-install -y -u xbps
  mnn::targets::step "Updating xbps packages" xbps-install -y -u
}

mnn::targets::steps_emerge()
{
  mnn::targets::step "Synchronizing emerge repositories" emerge --sync
  mnn::targets::step "Updating emerge world set" emerge --ask=n --update --deep --newuse @world
}

mnn::targets::steps_eopkg()
{
  mnn::targets::step "Upgrading eopkg packages" eopkg -y upgrade
}

mnn::targets::steps_snap()
{
  mnn::targets::step "Refreshing snap packages" snap refresh
}

mnn::targets::steps_flatpak()
{
  mnn::targets::step_scoped user "Updating user flatpak packages" flatpak update --user --assumeyes --noninteractive
  mnn::targets::step_scoped sudo "Updating system flatpak packages" flatpak update --system --assumeyes --noninteractive
}

mnn::targets::steps_pkg_freebsd()
{
  mnn::targets::step "Updating FreeBSD pkg repositories" pkg update
  mnn::targets::step "Upgrading FreeBSD pkg packages" pkg upgrade -y
  mnn::targets::step "Removing orphaned FreeBSD pkg packages" pkg autoremove -y
}

mnn::targets::steps_pkg_termux()
{
  mnn::targets::step "Updating Termux repositories" pkg update -y
  mnn::targets::step "Upgrading Termux packages" pkg upgrade -y
  mnn::targets::step "Removing orphaned Termux packages" pkg autoremove -y
}

mnn::targets::steps_pkgin()
{
  mnn::targets::step "Updating pkgin repositories" pkgin -y update
  mnn::targets::step "Upgrading pkgin packages" pkgin -y full-upgrade
}

mnn::targets::steps_pkg_add()
{
  mnn::targets::step "Updating OpenBSD packages" pkg_add -u
}

mnn::targets::steps_port()
{
  mnn::targets::step "Updating MacPorts" port -N selfupdate
  mnn::targets::step "Upgrading outdated MacPorts ports" port -N upgrade outdated
  mnn::targets::step "Removing inactive MacPorts ports" port -N uninstall inactive
}

mnn::targets::steps_brew()
{
  mnn::targets::step "Updating brew metadata" env HOMEBREW_NO_AUTO_UPDATE=1 brew update
  mnn::targets::step "Upgrading brew packages" env HOMEBREW_NO_ASK=1 HOMEBREW_NO_AUTO_UPDATE=1 brew upgrade
  mnn::targets::step "Cleaning brew cache" env HOMEBREW_NO_ASK=1 HOMEBREW_NO_AUTO_UPDATE=1 brew cleanup
}

mnn::targets::steps_nix()
{
  mnn::targets::step "Upgrading determinate packages" determinate-nixd upgrade
}

mnn::targets::steps_rpm_ostree()
{
  mnn::targets::step "Upgrading rpm-ostree deployment" rpm-ostree upgrade
}

mnn::targets::steps_transactional()
{
  mnn::targets::step "Running transactional update" transactional-update -n dup
}

mnn::targets::steps_rustup()
{
  mnn::targets::step "Updating Rust toolchains" rustup update
}

mnn::targets::steps_uv()
{
  mnn::targets::step "Upgrading uv tools" uv tool upgrade --all
}

mnn::targets::steps_pipx()
{
  mnn::targets::step "Upgrading pipx packages" pipx upgrade-all
}

mnn::targets::steps_bun()
{
  mnn::targets::step "Upgrading bun" bun upgrade
}

mnn::targets::steps_pnpm()
{
  mnn::targets::step "Upgrading pnpm" pnpm self-update
}

mnn::targets::steps_npm()
{
  mnn::targets::step "Updating global npm packages" npm update -g
}

mnn::targets::steps_conda()
{
  mnn::targets::step "Updating conda packages" "$_MNN_CMD" update --all -y
}

mnn::targets::steps_soar()
{
  mnn::targets::step "Syncing soar index" soar sync
  mnn::targets::step "Updating soar packages" soar update
}

mnn::targets::steps_aur()
{
  local helper=$_MNN_CMD
  local -a helper_args=()
  case $helper in
    yay) helper_args=(--answerclean None --answerdiff None --answeredit None) ;;
    paru) helper_args=(--skipreview) ;;
    pikaur) helper_args=(--noedit --nodiff) ;;
    trizen) helper_args=(--noconfirm --noedit) ;;
  esac
  mnn::targets::step "Upgrading AUR packages with $helper" "$helper" -Syu --noconfirm "${helper_args[@]}"
}

mnn::targets::steps_winget()
{
  mnn::targets::step "Upgrading winget packages" winget upgrade --all --silent --accept-package-agreements --accept-source-agreements
}

mnn::targets::steps_scoop()
{
  mnn::targets::step "Updating scoop" scoop update
  mnn::targets::step "Upgrading scoop apps" scoop update '*'
}

mnn::targets::steps_cargo()
{
  if command -v cargo-install-update > /dev/null 2>&1 && mnn::targets::resolve cargo cargo-install-update; then
    mnn::targets::step "Updating cargo-installed crates" cargo install-update -a
    return 0
  fi
  mnn::targets::skip "cargo-install-update is not installed; install cargo-update so only crates with a newer version are rebuilt"
}

mnn::targets::steps_msys2()
{
  mnn::targets::step "Upgrading MSYS2 packages" pacman -Syu --noconfirm
}

mnn::targets::steps_choco()
{
  mnn::targets::step "Upgrading chocolatey packages" choco upgrade all -y
}

mnn::targets::snapshot_argv()
{
  local name=$1
  _SNAP_ARGV=()
  case $name in
    brew) _SNAP_ARGV=(brew list --versions) ;;
    npm) _SNAP_ARGV=(npm ls -g --depth=0) ;;
    pnpm) _SNAP_ARGV=(pnpm ls -g --depth=0) ;;
    uv) _SNAP_ARGV=(uv tool list) ;;
    pipx) _SNAP_ARGV=(pipx list --short) ;;
    cargo) _SNAP_ARGV=(cargo install --list) ;;
    rustup) _SNAP_ARGV=(rustup toolchain list) ;;
    flatpak) _SNAP_ARGV=(flatpak list --user "--columns=application,version") ;;
  esac
}

mnn::targets::snapshot_entries()
{
  local target=$1 line token name ver
  local -a lines=()
  mapfile -t lines
  for line in "${lines[@]}"; do
    case $target in
      npm | pnpm)
        [[ $line == *"── "* ]] || continue
        token=${line#*── }
        name=${token%@*}
        ver=${token##*@}
        ;;
      uv)
        [[ $line =~ ^([^[:space:]]+)\ v([^[:space:]]+)$ ]] || continue
        name=${BASH_REMATCH[1]}
        ver=${BASH_REMATCH[2]}
        ;;
      pipx)
        [[ $line =~ ^([^[:space:]]+)\ ([^[:space:]]+)$ ]] || continue
        name=${BASH_REMATCH[1]}
        ver=${BASH_REMATCH[2]}
        ;;
      cargo)
        [[ $line =~ ^([^[:space:]]+)\ v([^[:space:]:]+):$ ]] || continue
        name=${BASH_REMATCH[1]}
        ver=${BASH_REMATCH[2]}
        ;;
      *) continue ;;
    esac
    [[ -n $name && -n $ver && $name != "$ver" ]] || continue
    printf '%s\t%s\n' "$name" "$ver"
  done
}

mnn::targets::pin_command()
{
  local target=$1 name=$2 ver=$3
  _PIN_CMD=
  [[ $name =~ ^[@A-Za-z0-9._/+-]+$ && $ver =~ ^[A-Za-z0-9._+-]+$ ]] || return 1
  case $target in
    npm) _PIN_CMD="npm install -g $name@$ver" ;;
    pnpm) _PIN_CMD="pnpm add -g $name@$ver" ;;
    uv) _PIN_CMD="uv tool install $name==$ver" ;;
    pipx) _PIN_CMD="pipx install $name==$ver" ;;
    cargo) _PIN_CMD="cargo install $name --version $ver --locked" ;;
    *) return 2 ;;
  esac
}

mnn::targets::rollback_report()
{
  local dir=$1 file target name ver cur entries
  local -A now=()
  for file in "$dir"*.txt; do
    [[ -f $file ]] || continue
    target=$(basename -- "$file" .txt)
    entries=$(mnn::targets::snapshot_entries "$target" < "$file")
    printf '%s:\n' "$target"
    if [[ -z $entries ]]; then
      case $target in
        npm | pnpm | uv | pipx | cargo) printf '  no packages were recorded\n' ;;
        *) printf '  no pin command for this target; restore its packages by hand\n' ;;
      esac
      continue
    fi
    mnn::targets::snapshot_argv "$target"
    now=()
    if command -v "${_SNAP_ARGV[0]}" > /dev/null 2>&1; then
      while IFS=$'\t' read -r name ver; do
        now[$name]=$ver
      done < <("${_SNAP_ARGV[@]}" 2> /dev/null 9>&- | mnn::targets::snapshot_entries "$target")
    fi
    local changed=0
    while IFS=$'\t' read -r name ver; do
      cur=${now[$name]-missing}
      [[ $cur == "$ver" ]] && continue
      changed=$((changed + 1))
      printf '  %s: %s, now %s\n' "$name" "$ver" "$cur"
      if mnn::targets::pin_command "$target" "$name" "$ver"; then
        printf '    %s\n' "$_PIN_CMD"
      else
        printf '    not pinned: the name or version is not a safe command word\n'
      fi
    done <<< "$entries"
    if ((changed == 0)); then
      printf '  unchanged since this run\n'
    fi
  done
}

mnn::targets::register_all()
{
  mnn::targets::reg apt sudo linux,termux apt-get
  mnn::targets::reg dnf sudo linux dnf
  mnn::targets::reg yum sudo linux yum
  if mnn::targets::available dnf; then
    MNN_DETECT[yum]=
  fi
  mnn::targets::reg zypper sudo linux zypper
  mnn::targets::reg pacman sudo linux pacman
  mnn::targets::reg apk sudo linux apk
  mnn::targets::reg xbps sudo linux xbps-install
  mnn::targets::reg emerge sudo linux emerge
  mnn::targets::reg eopkg sudo linux eopkg
  mnn::targets::reg snap sudo linux snap
  mnn::targets::reg flatpak user linux flatpak
  mnn::targets::reg rpm_ostree sudo linux rpm-ostree
  mnn::targets::reg transactional sudo linux transactional-update
  mnn::targets::reg pkg_freebsd sudo freebsd pkg
  mnn::targets::reg pkg_termux user termux pkg
  mnn::targets::reg pkgin sudo netbsd pkgin
  mnn::targets::reg pkg_add sudo openbsd pkg_add
  mnn::targets::reg port sudo darwin port
  mnn::targets::reg brew user darwin,linux brew
  mnn::targets::reg nix sudo linux,darwin determinate-nixd
  mnn::targets::reg rustup user any rustup
  mnn::targets::reg cargo user any cargo
  mnn::targets::reg uv user any uv
  mnn::targets::reg pipx user any pipx
  mnn::targets::reg bun user any bun
  mnn::targets::reg pnpm user any pnpm
  mnn::targets::reg npm user any npm
  mnn::targets::reg conda user any "conda mamba micromamba"
  mnn::targets::reg soar user linux soar
  mnn::targets::reg aur user linux "yay paru pikaur trizen"
  mnn::targets::reg winget user windows winget
  mnn::targets::reg scoop user windows scoop
  mnn::targets::reg choco admin windows choco
  mnn::targets::reg msys2 user windows pacman
  mnn::targets::group npm node
  mnn::targets::group pnpm node
  mnn::targets::group bun node
  mnn::targets::group uv python
  mnn::targets::group pipx python
  mnn::targets::group conda python
  mnn::targets::group cargo rust
  mnn::targets::group rustup rust
  mnn::targets::sim apt apt-get -s -y upgrade
  mnn::targets::sim dnf dnf check-update
  mnn::targets::sim yum yum check-update
  mnn::targets::sim zypper zypper -n list-updates
  mnn::targets::sim pacman pacman -Qu
  mnn::targets::sim apk apk version -l '<'
  mnn::targets::sim emerge emerge --pretend --update --deep --newuse @world
  mnn::targets::sim eopkg eopkg list-upgrades
  mnn::targets::sim xbps xbps-install -Mun
  mnn::targets::sim pkgin pkgin -n full-upgrade
  mnn::targets::sim pkg_freebsd pkg upgrade -n
  mnn::targets::sim pkg_termux apt list --upgradable
  mnn::targets::sim pkg_add pkg_add -n -u
  mnn::targets::sim port port outdated
  mnn::targets::sim brew brew outdated
  mnn::targets::sim flatpak flatpak remote-ls --user --updates
  mnn::targets::sim snap snap refresh --list
  mnn::targets::sim rpm_ostree rpm-ostree upgrade --check
  mnn::targets::sim rustup rustup check
  mnn::targets::sim cargo cargo install-update -l
  mnn::targets::sim pipx pipx list --outdated --output json
  mnn::targets::sim pnpm pnpm outdated -g
  mnn::targets::sim npm npm outdated -g
  mnn::targets::sim conda conda update --all --dry-run
  mnn::targets::sim winget winget upgrade
  mnn::targets::sim scoop scoop status
  mnn::targets::sim choco choco outdated
  mnn::targets::sim msys2 pacman -Qu
  if mnn::targets::available aur; then
    mnn::targets::sim aur "$_MNN_CMD" -Qu
  fi
}
