# SPDX-FileCopyrightText: 2026 Farhan Kurnia Pratama
#
# SPDX-License-Identifier: MIT OR Apache-2.0

# shellcheck shell=bash
# shellcheck disable=SC2034,SC2016
[[ ${_MNN_BACKENDS_LOADED-} == 1 ]] && return 0
_MNN_BACKENDS_LOADED=1
std::core::import cli

mnn::backends::quote()
{
  local s=$1
  printf "'%s'" "${s//\'/\'\\\'\'}"
}

mnn::backends::check_path()
{
  local path=$1
  [[ $path == /* ]] || std::cli::die "scheduler path must be absolute: $path"
  if [[ $path == *[[:cntrl:]\"\'\$\`\\%]* ]]; then
    std::cli::die "scheduler path contains a character that init systems would interpret: $path"
  fi
}

mnn::backends::check_name()
{
  [[ $1 =~ ^[a-z][a-z0-9_-]*$ ]] || std::cli::die "invalid job name: $1"
}

mnn::backends::xml_escape()
{
  local s=$1
  s=${s//&/&amp;}
  s=${s//</&lt;}
  s=${s//>/&gt;}
  s=${s//\"/&quot;}
  s=${s//\'/&apos;}
  printf '%s' "$s"
}

mnn::backends::render_systemd_scheduler_service()
{
  local exec_line=$1 user=$2 group=$3 unit_user=$4 env_lines=${5-}
  printf '[Unit]\nDescription=mnn scheduler\nAfter=network-online.target\n\n[Service]\nType=simple\n'
  if [[ -n $env_lines ]]; then
    printf '%s\n' "$env_lines"
  fi
  if [[ $unit_user == system ]]; then
    printf 'User=%s\nGroup=%s\n' "$user" "$group"
  fi
  printf 'ExecStart=%s\nNoNewPrivileges=yes\nPrivateTmp=yes\n' "$exec_line"
  printf 'Restart=on-failure\nRestartSec=5s\nTimeoutStopSec=1800\nKillMode=process\n'
  printf 'Nice=10\nIOSchedulingClass=best-effort\nIOSchedulingPriority=7\n'
  if [[ $unit_user == user ]]; then
    printf '\n[Install]\nWantedBy=default.target\n'
  else
    printf '\n[Install]\nWantedBy=multi-user.target\n'
  fi
}

mnn::backends::render_cron_line()
{
  local name=$1 fields=$2 exec_line=$3
  printf '%s %s # mnn:%s\n' "$fields" "$exec_line" "$name"
}

mnn::backends::render_launchd()
{
  local name=$1 exec_bin=$2
  mnn::backends::check_name "$name"
  mnn::backends::check_path "$exec_bin"
  exec_bin=$(mnn::backends::xml_escape "$exec_bin")
  printf '<?xml version="1.0" encoding="UTF-8"?>\n'
  printf '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">\n'
  printf '<plist version="1.0">\n<dict>\n'
  printf '  <key>Label</key>\n  <string>id.my.fkp.easyutils.mnn.%s</string>\n' "$name"
  printf '  <key>ProgramArguments</key>\n  <array>\n'
  printf '    <string>%s</string>\n' "$exec_bin" "--scheduler" "$name"
  printf '  </array>\n  <key>RunAtLoad</key>\n  <true/>\n  <key>KeepAlive</key>\n  <true/>\n'
  printf '</dict>\n</plist>\n'
}

mnn::backends::render_service_script()
{
  local init=$1 name=$2 exec_bin=$3 user=${4-} quoted
  mnn::backends::check_name "$name"
  if [[ $init == openrc || $init == sysvinit ]]; then
    [[ $user =~ ^[a-z_][a-z0-9_-]*$ ]] || std::cli::die "invalid service user: $user"
  fi
  mnn::backends::check_path "$exec_bin"
  quoted=$(mnn::backends::quote "$exec_bin")
  case $init in
    runit)
      printf '#!/bin/sh\nexec %s --scheduler %s\n' "$quoted" "$name"
      ;;
    dinit)
      printf 'type = process\ncommand = "%s" --scheduler %s\nrestart = true\n' "$exec_bin" "$name"
      ;;
    openrc)
      printf '#!/sbin/openrc-run\n\ndescription="mnn job %s"\ncommand="%s"\ncommand_args="--scheduler %s"\ncommand_user="%s"\ncommand_background=true\npidfile="/run/mnn-%s.pid"\n\ndepend() {\n  need localmount\n}\n' "$name" "$exec_bin" "$name" "$user" "$name"
      ;;
    sysvinit)
      printf '#!/bin/sh\n### BEGIN INIT INFO\n# Provides: mnn-%s\n# Required-Start: $local_fs\n# Default-Start: 2 3 4 5\n# Default-Stop: 0 1 6\n# Short-Description: mnn job %s\n### END INIT INFO\ncase "$1" in\n  start) su -s /bin/sh -c "exec %s --scheduler %s" %s & ;;\n  *) exit 0 ;;\nesac\n' "$name" "$name" "$quoted" "$name" "$user"
      ;;
    *) std::cli::die "unknown init system: $init" ;;
  esac
}

mnn::backends::detect_init()
{
  if [[ $(uname -s 2> /dev/null) == Darwin ]]; then
    _SCH_INIT=launchd
  elif [[ -d /run/systemd/system ]]; then
    _SCH_INIT=systemd
  elif [[ -d /run/runit || -d /etc/runit ]]; then
    _SCH_INIT=runit
  elif [[ -x /sbin/openrc-run || -f /run/openrc/softlevel ]]; then
    _SCH_INIT=openrc
  elif [[ -d /etc/dinit.d ]]; then
    _SCH_INIT=dinit
  elif command -v crontab > /dev/null 2>&1; then
    _SCH_INIT=cron
  else
    _SCH_INIT=sysvinit
  fi
}
