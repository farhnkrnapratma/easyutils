# SPDX-FileCopyrightText: 2026 Farhan Kurnia Pratama
#
# SPDX-License-Identifier: MIT OR Apache-2.0

# shellcheck shell=bash
# shellcheck disable=SC2034,SC2004
[[ ${_MNN_JOBS_LOADED-} == 1 ]] && return 0
_MNN_JOBS_LOADED=1
std::core::import cli config fs lock log notify toml mnn/schedule mnn/backends mnn/sync

mnn::jobs::load_jobs()
{
  local i n name
  JOB_NAMES=()
  JOB_COUNT=0
  std::toml::len n job 2> /dev/null || n=0
  for ((i = 0; i < n; i++)); do
    std::config::get name "job.$i.name" 2> /dev/null || name=
    if [[ -z $name ]]; then
      std::cli::die "job $i has no name"
    fi
    if [[ ! $name =~ ^[a-z][a-z0-9_-]*$ ]]; then
      std::cli::die "job name must be lowercase letters, digits, '-' or '_': $name"
    fi
    JOB_NAMES+=("$name")
    JOB_INDEX[$name]=$i
  done
  JOB_COUNT=${#JOB_NAMES[@]}
}

mnn::jobs::job_get()
{
  local name=$1 key=$2 default=${3-} idx v
  idx=${JOB_INDEX[$name]-}
  if [[ -n $idx ]] && std::config::get v "job.$idx.$key" 2> /dev/null; then
    _MJ_VAL=$v
  elif [[ -n $default ]]; then
    _MJ_VAL=$default
  else
    _MJ_VAL=
  fi
}

mnn::jobs::job_kind()
{
  mnn::jobs::job_get "$1" kind mnn
  _MJ_KIND=$_MJ_VAL
}

mnn::jobs::notify_flag()
{
  local name=$1 event=$2 v
  v=
  if [[ -n ${JOB_INDEX[$name]-} ]]; then
    std::config::get v "job.${JOB_INDEX[$name]}.notify.$event" 2> /dev/null || v=
  fi
  if [[ -z $v ]]; then
    std::config::get v "notify.$event" 2> /dev/null || v=true
  fi
  [[ $v == true ]]
}

mnn::jobs::send_event()
{
  local job=$1 event=$2 title=$3 body=$4 urgency=$5 enabled
  std::config::get enabled notify.enable 2> /dev/null || enabled=true
  [[ $enabled == true ]] || return 0
  mnn::jobs::notify_flag "$job" "$event" || return 0
  std::notify::send "$urgency" "mnn-$job" "$title" "$body"
}

mnn::jobs::run_job()
{
  local name=$1 rc=0 status t0 t1 title body i
  _mnn_now_us
  t0=$_MNN_NOW
  mnn::jobs::job_kind "$name"
  case $_MJ_KIND in
    mnn) mnn::jobs::run_mnn_job "$name" || rc=$? ;;
    vcs) mnn::jobs::run_vcs_job "$name" || rc=$? ;;
    rsync) mnn::jobs::run_rsync_job "$name" || rc=$? ;;
    *) std::cli::die "job $name: unknown kind $_MJ_KIND" ;;
  esac
  _mnn_now_us
  t1=$_MNN_NOW
  _mnn_format_elapsed "$((t1 - t0))"
  if [[ $_MJ_KIND == mnn ]]; then
    body=""
    for ((i = 0; i < ${#_MNN_DETAILS[@]}; i++)); do
      body+="${body:+$'\n'}${_MNN_DETAILS[i]}"
    done
    body+="${body:+$'\n\n'}Summary: ${_MNN_SUMMARY_TEXT-}"
  else
    body="job $name completed"
  fi
  if ((rc == 0)); then
    status=ok
    title="Auto update successful (took $_MNN_ELAPSED)"
    [[ $_MJ_KIND == mnn ]] || title="mnn: $name finished"
    mnn::jobs::send_event "$name" on_success "$title" "$body" low
  else
    status=failed
    title="Auto update failed (took $_MNN_ELAPSED)"
    [[ $_MJ_KIND == mnn ]] || title="mnn: $name failed"
    if [[ $_MJ_KIND != mnn ]]; then
      body="job $name exited with $rc; log: ${STD_LOGFILE:-none}"
    fi
    mnn::jobs::send_event "$name" on_failure "$title" "$body" critical
  fi
  if ((STD_DRY_RUN == 0)); then
    mnn::jobs::write_state "$name" "$status" "$rc"
  fi
  return "$rc"
}

mnn::jobs::service_env()
{
  local login_env dir out='' seen=':' var val
  local -a dirs=() vars=(PNPM_HOME BUN_INSTALL CARGO_HOME RUSTUP_HOME NPM_CONFIG_PREFIX)
  login_env=$(bash -lc 'printf "%s\n" "$PATH"; for v in "$@"; do printf "%s=%s\n" "$v" "${!v-}"; done' bash "${vars[@]}" 2> /dev/null || true)
  local path_line=${login_env%%$'\n'*}
  local -a rest=()
  mapfile -t rest <<< "${login_env#*$'\n'}"
  IFS=: read -r -a dirs <<< "$path_line:$PATH"
  for dir in "${dirs[@]}"; do
    [[ $dir == /* && -d $dir ]] || continue
    [[ $dir =~ [[:space:]\"\'\$\\] ]] && continue
    [[ $seen == *":$dir:"* ]] && continue
    seen+="$dir:"
    out+="${out:+:}$dir"
  done
  printf 'Environment="PATH=%s"\n' "$out"
  for var in "${rest[@]}"; do
    [[ -n $var ]] || continue
    key=${var%%=*}
    val=${var#*=}
    [[ -n $val && $val != *[[:space:]\"\'\$\\]* ]] || continue
    printf 'Environment="%s=%s"\n' "$key" "$val"
  done
}

mnn::jobs::run_mnn_job()
{
  local name=$1 t
  local -a targets=()
  _MNN_DETAILS=()
  mnn::jobs::job_get "$name" targets
  std::config::list_get targets "job.${JOB_INDEX[$name]}.targets" 2> /dev/null || targets=()
  if ((${#targets[@]} == 0)); then
    targets=(auto)
  fi
  SELECTED=()
  CLI_TARGETS=("${targets[@]}")
  FAILED_TARGETS=()
  RAN_TARGETS=()
  SKIPPED_TARGETS=()
  _mnn_select_targets
  MNN_ELEVATE=never
  std::log::info "job $name: ${SELECTED[*]:-no targets}"
  if ((MNN_PARALLEL && STD_DRY_RUN == 0)); then
    _mnn_run_parallel
  else
    _mnn_run_serial
  fi
  _mnn_summary
  ((${#FAILED_TARGETS[@]} == 0))
}

mnn::jobs::run_vcs_job()
{
  local name=$1 vcs op path rc=0
  mnn::jobs::job_get "$name" vcs git
  vcs=$_MJ_VAL
  mnn::jobs::job_get "$name" operation fetch
  op=$_MJ_VAL
  mnn::jobs::job_get "$name" path
  path=$_MJ_VAL
  [[ -n $path ]] || std::cli::die "job $name: path is required"
  path=${path/#\~/$HOME}
  [[ -d $path && -O $path ]] || std::cli::die "job $name: $path is not a directory you own"
  mnn::sync::env_noninteractive
  if [[ $op == pull ]] && ! mnn::sync::worktree_clean "$vcs" "$path"; then
    std::log::warn "$name: worktree is not clean, pull skipped"
    return 0
  fi
  mnn::sync::vcs_argv "$vcs" "$op" "$path" "$STD_DRY_RUN" || std::cli::die "job $name: $_SYNC_SKIP"
  if ((STD_DRY_RUN)); then
    std::log::dry "$name: ${_SYNC_ARGV[*]}"
    return 0
  fi
  if [[ $vcs == git && $op == pull ]]; then
    git -c core.hooksPath=/dev/null -C "$path" fetch --quiet 9>&- || {
      std::log::error "$name: fetch failed"
      return 1
    }
    mnn::sync::git_relation "$path"
    case $_SYNC_REL in
      behind) ;;
      current)
        std::log::info "$name: already up to date"
        return 0
        ;;
      no-upstream)
        std::log::warn "$name: no upstream branch, pull skipped"
        return 0
        ;;
      diverged)
        std::log::warn "$name: history has diverged from upstream, pull skipped"
        return 0
        ;;
    esac
  fi
  "${_SYNC_ARGV[@]}" 9>&- || rc=$?
  if ((rc == 0)) && [[ -n ${_SYNC_FOLLOW[*]-} && $op == pull ]]; then
    "${_SYNC_FOLLOW[@]}" 9>&- || rc=$?
  fi
  return "$rc"
}

mnn::jobs::run_rsync_job()
{
  local name=$1 src dst del rc=0
  local -a extra=()
  mnn::jobs::job_get "$name" source
  src=$_MJ_VAL
  mnn::jobs::job_get "$name" destination
  dst=$_MJ_VAL
  mnn::jobs::job_get "$name" delete false
  del=$_MJ_VAL
  std::config::list_get extra "job.${JOB_INDEX[$name]}.args" 2> /dev/null || extra=()
  src=${src/#\~/$HOME}
  [[ -n $src && -n $dst ]] || std::cli::die "job $name: source and destination are required"
  local del_flag=0 dry_flag=0
  [[ $del == true ]] && del_flag=1
  ((STD_DRY_RUN)) && dry_flag=1
  mnn::sync::rsync_argv "$src" "$dst" "$del_flag" "$dry_flag" "${extra[@]}" || std::cli::die "job $name: $_SYNC_SKIP"
  if ((STD_DRY_RUN)); then
    std::log::dry "$name: ${_SYNC_ARGV[*]}"
  fi
  "${_SYNC_ARGV[@]}" 9>&- || rc=$?
  return "$rc"
}

mnn::jobs::state_file()
{
  printf '%s/jobs/%s.state' "$MNN_STATE_DIR" "$1"
}

mnn::jobs::write_state()
{
  local name=$1 status=$2 rc=$3 file ts
  file=$(mnn::jobs::state_file "$name")
  ts=$(date +%s)
  mkdir -p -- "$MNN_STATE_DIR/jobs"
  mnn::schedule::write_state "$file" "last_run=$ts" "last_status=$status" "last_exit=$rc"
}

mnn::jobs::read_state()
{
  local file key val
  _MJ_LAST_RUN=0
  file=$(mnn::jobs::state_file "$1")
  [[ -f $file ]] || return 0
  while IFS='=' read -r key val; do
    if [[ $key == last_run ]]; then
      _MJ_LAST_RUN=$val
    fi
  done < "$file"
}

mnn::jobs::job_next_due()
{
  local name=$1 reference=$2 dates kind h m dom dow_list random fixed random_seconds offset hash next
  local -a dows=()
  mnn::jobs::job_get "$name" dates
  dates=$_MJ_VAL
  [[ -n $dates ]] || std::cli::die "job $name: dates is required for the scheduler"
  mnn::schedule::parse_dates "$dates" || std::cli::die "job $name: unsupported dates: $dates"
  kind=$_SCH_KIND
  h=$_SCH_H
  m=$_SCH_M
  dom=$_SCH_DOM
  if ((${#_SCH_DOW[@]})); then
    dow_list=$(
      IFS=,
      printf '%s' "${_SCH_DOW[*]}"
    )
  else
    dow_list=
  fi
  mnn::schedule::next_due "$kind" "$reference" "$h" "$m" "$dom" "$dow_list" || std::cli::die "job $name: cannot compute next run"
  next=$_SCH_NEXT

  std::config::get random schedule.randomized_delay_sec 2> /dev/null || random=0
  std::config::get fixed schedule.fixed_random_delay 2> /dev/null || fixed=true
  random=${random:-0}
  mnn::schedule::duration_seconds "$random" || std::cli::die "invalid schedule.randomized_delay_sec: $random"
  random_seconds=$_SCH_SECS
  if ((random_seconds > 0)); then
    if [[ $fixed == true ]]; then
      hash=$(printf '%s' "$name" | cksum)
      hash=${hash%% *}
      offset=$((hash % (random_seconds + 1)))
    else
      offset=$(((RANDOM * 32768 + RANDOM) % (random_seconds + 1)))
    fi
    next=$((next + offset))
  fi
  _MJ_NEXT_DUE=$next
}

mnn::jobs::scheduler_all()
{
  local name now next earliest delay persistent
  local -A due_times=()
  local -a enabled_jobs=()
  std::config::get persistent schedule.persistent 2> /dev/null || persistent=true
  now=$(date +%s)
  for name in "${JOB_NAMES[@]}"; do
    mnn::jobs::job_get "$name" enabled true
    [[ $_MJ_VAL == true ]] || continue
    mnn::jobs::job_next_due "$name" "$now"
    next=$_MJ_NEXT_DUE
    if [[ $persistent == true ]]; then
      mnn::jobs::read_state "$name"
      if ((_MJ_LAST_RUN > 0)); then
        mnn::jobs::job_next_due "$name" "$_MJ_LAST_RUN"
        if ((_MJ_NEXT_DUE <= now)); then
          next=$now
        fi
      fi
    fi
    enabled_jobs+=("$name")
    due_times[$name]=$next
  done
  if ((${#enabled_jobs[@]} == 0)); then
    std::log::info "no enabled scheduled jobs"
    return 0
  fi

  while ((! MNN_STOP)); do
    earliest=
    for name in "${enabled_jobs[@]}"; do
      next=${due_times[$name]}
      if [[ -z $earliest ]] || ((next < earliest)); then
        earliest=$next
      fi
    done
    now=$(date +%s)
    delay=$((earliest - now))
    while ((delay > 0 && ! MNN_STOP)); do
      sleep "$((delay > 60 ? 60 : delay))"
      now=$(date +%s)
      delay=$((earliest - now))
    done
    ((MNN_STOP)) && break
    now=$(date +%s)
    for name in "${enabled_jobs[@]}"; do
      ((MNN_STOP)) && break
      if ((${due_times[$name]} <= now)); then
        mnn::jobs::run_scheduled_job "$name" || std::log::warn "job $name exited with an error; scheduling the next run"
        now=$(date +%s)
        mnn::jobs::job_next_due "$name" "$now"
        due_times[$name]=$_MJ_NEXT_DUE
      fi
    done
  done
  ((MNN_STOP)) && return 130
}

mnn::jobs::run_scheduled_job()
{
  local name=$1 rc=0
  if ((STD_DRY_RUN)); then
    mnn::jobs::run_job "$name"
    return $?
  fi
  if ! std::lock::try "$MNN_STATE_DIR/mnn.lock"; then
    std::log::warn "job $name: another mnn process is running; this scheduled run was skipped"
    return 0
  fi
  mnn::jobs::run_job "$name" || rc=$?
  if ! std::lock::release; then
    std::log::error "job $name: failed to release the update lock"
    return 1
  fi
  return "$rc"
}

mnn::jobs::scheduler_loop()
{
  local name=$1 dates random fixed persistent now next delay kind h m dom dow
  mnn::jobs::job_get "$name" dates
  dates=$_MJ_VAL
  [[ -n $dates ]] || std::cli::die "job $name: dates is required for the scheduler"
  mnn::schedule::parse_dates "$dates" || std::cli::die "job $name: unsupported dates: $dates"
  while ((! MNN_STOP)); do
    now=$(date +%s)
    kind=$_SCH_KIND
    h=$_SCH_H m=$_SCH_M dom=$_SCH_DOM
    dow=
    if [[ ${#_SCH_DOW[@]} -gt 0 ]]; then
      dow=$(
        IFS=,
        printf '%s' "${_SCH_DOW[*]}"
      )
    fi
    mnn::schedule::next_due "$kind" "$now" "$h" "$m" "$dom" "$dow" || std::cli::die "job $name: cannot compute next run"
    next=$_SCH_NEXT
    mnn::jobs::read_state "$name"
    if ((_MJ_LAST_RUN > 0 && _MJ_LAST_RUN < next - 86400 && now > next)); then
      next=$now
    fi
    delay=$((next - now))
    while ((delay > 0 && ! MNN_STOP)); do
      sleep "$((delay > 60 ? 60 : delay))"
      now=$(date +%s)
      delay=$((next - now))
    done
    ((MNN_STOP)) && break
    mnn::jobs::run_scheduled_job "$name" || std::log::warn "job $name exited with an error; scheduling the next run"
  done
  ((MNN_STOP)) && return 130
}

mnn::jobs::render_systemd()
{
  local level=$1
  printf '### mnn.service\n'
  mnn::backends::check_path "$MNN_EXEC"
  mnn::backends::render_systemd_scheduler_service \
    "$(mnn::backends::quote "$MNN_EXEC") --scheduler-all" \
    "$(id -un)" "$(id -gn)" "$level" "$(mnn::jobs::service_env)"
}

mnn::jobs::exec_line()
{
  local name=$1 mode=$2
  mnn::backends::check_name "$name"
  mnn::backends::check_path "$MNN_EXEC"
  printf '%s --%s %s' "$(mnn::backends::quote "$MNN_EXEC")" "$mode" "$(mnn::backends::quote "$name")"
}

mnn::jobs::cron_fields()
{
  local name=$1
  mnn::jobs::job_get "$name" dates daily
  mnn::schedule::cron_fields "$_MJ_VAL" || std::cli::die "job $name: cannot express '$_MJ_VAL' in cron"
  _MJ_CRON=$_SCH_CRON
}

mnn::jobs::render_all()
{
  local backend=$1 name enabled=0
  if [[ $backend == systemd ]]; then
    for name in "${JOB_NAMES[@]}"; do
      mnn::jobs::job_get "$name" enabled true
      [[ $_MJ_VAL == true ]] && enabled=1
    done
    if ((enabled)); then
      printf '# MNN scheduler (systemd, %s)\n' "$SCHED_LEVEL"
      mnn::jobs::render_systemd "$SCHED_LEVEL"
    fi
    return 0
  fi
  for name in "${JOB_NAMES[@]}"; do
    mnn::jobs::job_get "$name" enabled true
    [[ $_MJ_VAL == true ]] || continue
    case $backend in
      cron)
        mnn::jobs::cron_fields "$name"
        printf '%s\n' "$(mnn::backends::render_cron_line "$name" "$_MJ_CRON" "$(mnn::jobs::exec_line "$name" run-job)")"
        ;;
      launchd)
        printf '<!-- %s (launchd, scheduler loop) -->\n' "$name"
        mnn::backends::render_launchd "$name" "$MNN_EXEC"
        ;;
      runit | dinit | openrc | sysvinit)
        printf '# %s (%s, scheduler loop)\n' "$name" "$backend"
        mnn::backends::render_service_script "$backend" "$name" "$MNN_EXEC" "$(id -un)"
        ;;
      schtasks) mnn::jobs::schtasks_command "$name" ;;
      *) std::cli::die "unknown backend: $backend" ;;
    esac
  done
}

mnn::jobs::schtasks_command()
{
  local name=$1 at sc
  mnn::jobs::job_get "$name" dates daily
  mnn::schedule::parse_dates "$_MJ_VAL" || std::cli::die "job $name: unsupported dates"
  printf -v at '%02d:%02d' "$_SCH_H" "$_SCH_M"
  case $_SCH_KIND in
    hourly) sc="/SC HOURLY" ;;
    daily-at | daily) sc="/SC DAILY /ST $at" ;;
    weekly-at)
      local d names=''
      for d in "${_SCH_DOW[@]}"; do
        names+="${names:+,}${_SCH_DAYS[d]^^}"
      done
      sc="/SC WEEKLY /D $names /ST $at"
      ;;
    *) std::cli::die "job $name: schtasks cannot express '$_MJ_VAL'" ;;
  esac
  printf 'schtasks /Create /F /TN "mnn-%s" /TR "bash %s --scheduler %s" %s\n' "$name" "$MNN_EXEC" "$name" "$sc"
}

mnn::jobs::install_user_service()
{
  local backend=$1 name dir path body
  for name in "${JOB_NAMES[@]}"; do
    mnn::jobs::job_get "$name" enabled true
    [[ $_MJ_VAL == true ]] || continue
    case $backend in
      runit)
        dir="${XDG_CONFIG_HOME:-$HOME/.config}/sv/mnn-$name"
        path="$dir/run"
        body=$(mnn::backends::render_service_script runit "$name" "$MNN_EXEC")
        if ((STD_DRY_RUN)); then
          std::log::dry "write $path and link it into ${XDG_CONFIG_HOME:-$HOME/.config}/service"
          continue
        fi
        mkdir -p -- "$dir" "${XDG_CONFIG_HOME:-$HOME/.config}/service"
        printf '%s\n' "$body" > "$path"
        chmod 755 -- "$path"
        ln -sfn -- "$dir" "${XDG_CONFIG_HOME:-$HOME/.config}/service/mnn-$name"
        std::log::ok "runit service mnn-$name installed (needs a user runsvdir on ${XDG_CONFIG_HOME:-$HOME/.config}/service)"
        ;;
      dinit)
        path="${XDG_CONFIG_HOME:-$HOME/.config}/dinit.d/mnn-$name"
        body=$(mnn::backends::render_service_script dinit "$name" "$MNN_EXEC")
        if ((STD_DRY_RUN)); then
          std::log::dry "write $path"
          continue
        fi
        mkdir -p -- "${path%/*}"
        printf '%s\n' "$body" > "$path"
        std::log::ok "dinit service mnn-$name written to $path (start it with dinitctl --user)"
        ;;
      launchd)
        path="$HOME/Library/LaunchAgents/id.my.fkp.easyutils.mnn.$name.plist"
        body=$(mnn::backends::render_launchd "$name" "$MNN_EXEC")
        if ((STD_DRY_RUN)); then
          std::log::dry "write $path and load it with launchctl"
          continue
        fi
        mkdir -p -- "${path%/*}"
        printf '%s\n' "$body" > "$path"
        if command -v launchctl > /dev/null 2>&1; then
          launchctl load -w "$path" || std::log::warn "launchctl could not load $path"
        fi
        std::log::ok "launchd agent id.my.fkp.easyutils.mnn.$name written"
        ;;
      schtasks)
        if ((STD_DRY_RUN)); then
          mnn::jobs::schtasks_command "$name"
          continue
        fi
        case $(uname -s 2> /dev/null) in
          MINGW* | MSYS* | CYGWIN*)
            mnn::jobs::schtasks_command "$name" | sh || std::log::warn "schtasks failed for mnn-$name"
            ;;
          *) std::log::warn "schtasks is only used on Windows; command printed instead" ;;
        esac
        ;;
    esac
  done
}

mnn::jobs::remove_user_service()
{
  local backend=$1 name
  for name in "${JOB_NAMES[@]}"; do
    case $backend in
      runit)
        if ((STD_DRY_RUN)); then
          std::log::dry "remove runit service mnn-$name"
          continue
        fi
        rm -f -- "${XDG_CONFIG_HOME:-$HOME/.config}/service/mnn-$name"
        rm -rf -- "${XDG_CONFIG_HOME:-$HOME/.config}/sv/mnn-$name"
        ;;
      dinit)
        if ((STD_DRY_RUN)); then
          std::log::dry "remove dinit service mnn-$name"
          continue
        fi
        rm -f -- "${XDG_CONFIG_HOME:-$HOME/.config}/dinit.d/mnn-$name"
        ;;
      launchd)
        local plist="$HOME/Library/LaunchAgents/id.my.fkp.easyutils.mnn.$name.plist"
        if ((STD_DRY_RUN)); then
          std::log::dry "unload and remove $plist"
          continue
        fi
        if command -v launchctl > /dev/null 2>&1; then
          launchctl unload -w "$plist" 2> /dev/null || true
        fi
        rm -f -- "$plist"
        ;;
    esac
  done
}

mnn::jobs::systemd_system_install()
{
  local name text svc dir enabled=0
  if [[ -z $SCHED_ROOT ]]; then
    std::log::warn "system units go to /etc/systemd/system and need root. Render them with 'mnn schedule render --backend systemd --level system', install them with sudo, or stage them with --root DIR."
    mnn::jobs::render_all systemd
    return 0
  fi
  dir=$SCHED_ROOT/etc/systemd/system
  for name in "${JOB_NAMES[@]}"; do
    mnn::jobs::job_get "$name" enabled true
    [[ $_MJ_VAL == true ]] && enabled=1
  done
  if ((STD_DRY_RUN)); then
    std::log::dry "stage $dir/mnn.service"
    return 0
  fi
  mkdir -p -- "$dir"
  for name in "${JOB_NAMES[@]}"; do
    rm -f -- "$dir/mnn-$name.service" "$dir/mnn-$name.timer"
  done
  if ((enabled)); then
    text=$(mnn::jobs::render_systemd system)
    svc=$(printf '%s\n' "$text" | sed '1d')
    printf '%s\n' "$svc" > "$dir/mnn.service"
    std::log::ok "staged system service under $dir"
  else
    rm -f -- "$dir/mnn.service"
    std::log::ok "no enabled jobs; no system service staged"
  fi
}

mnn::jobs::init_system_install()
{
  local backend=$1 name dir body
  if [[ -z $SCHED_ROOT ]]; then
    std::log::warn "$backend services need root. Render them with 'mnn schedule render --backend $backend', install them as root, or stage them with --root DIR."
    mnn::jobs::render_all "$backend"
    return 0
  fi
  dir=$SCHED_ROOT/etc/init.d
  for name in "${JOB_NAMES[@]}"; do
    mnn::jobs::job_get "$name" enabled true
    [[ $_MJ_VAL == true ]] || continue
    body=$(mnn::backends::render_service_script "$backend" "$name" "$MNN_EXEC" "$(id -un)")
    if ((STD_DRY_RUN)); then
      std::log::dry "stage $dir/mnn-$name"
      continue
    fi
    mkdir -p -- "$dir"
    printf '%s\n' "$body" > "$dir/mnn-$name"
    chmod 755 -- "$dir/mnn-$name"
  done
  std::log::ok "staged $backend scripts under $dir"
}

mnn::jobs::cron_install()
{
  local current tmp block
  current=$(crontab -l 2> /dev/null || true)
  current=$(printf '%s\n' "$current" | sed '/^# BEGIN mnn schedule$/,/^# END mnn schedule$/d')
  block=$(mnn::jobs::render_all cron)
  std::fs::tmpfile || std::cli::die "cannot create a temporary file"
  tmp=$_STD_TMP_OUT
  {
    printf '%s\n' "$current" | sed '/^$/N;/^\n$/D'
    printf '# BEGIN mnn schedule\n%s\n# END mnn schedule\n' "$block"
  } > "$tmp"
  if ((STD_DRY_RUN)); then
    std::log::dry "crontab would become:"
    cat -- "$tmp"
    rm -f -- "$tmp"
    return 0
  fi
  crontab "$tmp"
  rm -f -- "$tmp"
  std::log::ok "installed mnn entries in the user crontab"
}

mnn::jobs::cron_remove()
{
  local current tmp
  current=$(crontab -l 2> /dev/null || true)
  std::fs::tmpfile || std::cli::die "cannot create a temporary file"
  tmp=$_STD_TMP_OUT
  printf '%s\n' "$current" | sed '/^# BEGIN mnn schedule$/,/^# END mnn schedule$/d' > "$tmp"
  if ((STD_DRY_RUN)); then
    std::log::dry "remove mnn entries from the user crontab"
    rm -f -- "$tmp"
    return 0
  fi
  crontab "$tmp"
  rm -f -- "$tmp"
  std::log::ok "removed mnn entries from the user crontab"
}

mnn::jobs::systemd_user_install()
{
  local dir="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user" name text svc enabled=0
  for name in "${JOB_NAMES[@]}"; do
    mnn::jobs::job_get "$name" enabled true
    [[ $_MJ_VAL == true ]] && enabled=1
  done
  if ((STD_DRY_RUN)); then
    std::log::dry "write $dir/mnn.service and replace per-job MNN units"
    return 0
  fi
  mkdir -p -- "$dir"
  for name in "${JOB_NAMES[@]}"; do
    if [[ -f $dir/mnn-$name.service || -f $dir/mnn-$name.timer ]]; then
      systemctl --user disable --now "mnn-$name.timer" 2> /dev/null || std::cli::die "could not disable legacy timer mnn-$name.timer"
      systemctl --user stop "mnn-$name.service" 2> /dev/null || std::cli::die "could not stop legacy service mnn-$name.service"
    fi
    rm -f -- "$dir/mnn-$name.service" "$dir/mnn-$name.timer"
  done
  if ((enabled)); then
    text=$(mnn::jobs::render_systemd user)
    svc=$(printf '%s\n' "$text" | sed '1d')
    printf '%s\n' "$svc" > "$dir/mnn.service"
    systemctl --user daemon-reload || std::cli::die "systemctl --user daemon-reload failed"
    systemctl --user enable mnn.service || std::cli::die "could not enable mnn.service"
    if systemctl --user is-active --quiet mnn.service; then
      systemctl --user restart mnn.service || std::cli::die "could not restart mnn.service"
    else
      systemctl --user start mnn.service || std::cli::die "could not start mnn.service"
    fi
    std::log::ok "systemd user service: mnn"
  else
    if [[ -f $dir/mnn.service ]]; then
      systemctl --user disable --now mnn.service 2> /dev/null || std::cli::die "could not disable mnn.service"
    fi
    rm -f -- "$dir/mnn.service"
    systemctl --user daemon-reload 2> /dev/null || true
    std::log::ok "no enabled jobs; mnn.service removed"
  fi
}

mnn::jobs::systemd_user_remove()
{
  local dir="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user" name
  if ((STD_DRY_RUN)); then
    std::log::dry "disable and remove mnn.service and legacy per-job units"
    return 0
  fi
  if [[ -f $dir/mnn.service ]]; then
    systemctl --user disable --now mnn.service 2> /dev/null || std::cli::die "could not disable mnn.service"
  fi
  rm -f -- "$dir/mnn.service"
  for name in "${JOB_NAMES[@]}"; do
    if [[ -f $dir/mnn-$name.service || -f $dir/mnn-$name.timer ]]; then
      systemctl --user disable --now "mnn-$name.timer" 2> /dev/null || std::cli::die "could not disable mnn-$name.timer"
      systemctl --user stop "mnn-$name.service" 2> /dev/null || std::cli::die "could not stop mnn-$name.service"
    fi
    rm -f -- "$dir/mnn-$name.service" "$dir/mnn-$name.timer"
  done
  systemctl --user daemon-reload 2> /dev/null || true
  std::log::ok "systemd user service removed"
}

mnn::jobs::cmd_schedule()
{
  local verb=$1 backend=$2
  if [[ $backend == auto ]]; then
    mnn::backends::detect_init
    backend=$_SCH_INIT
  fi
  case $verb in
    render)
      mnn::jobs::render_all "$backend"
      ;;
    install)
      case $backend in
        systemd)
          if [[ $SCHED_LEVEL == user ]]; then
            mnn::jobs::systemd_user_install
          else
            mnn::jobs::systemd_system_install
          fi
          ;;
        cron) mnn::jobs::cron_install ;;
        launchd | schtasks) mnn::jobs::install_user_service "$backend" ;;
        runit | dinit)
          if [[ $SCHED_LEVEL == user ]]; then
            mnn::jobs::install_user_service "$backend"
          else
            mnn::jobs::init_system_install "$backend"
          fi
          ;;
        openrc | sysvinit) mnn::jobs::init_system_install "$backend" ;;
        *) std::cli::die "unknown backend: $backend" ;;
      esac
      ;;
    remove)
      case $backend in
        systemd) mnn::jobs::systemd_user_remove ;;
        cron) mnn::jobs::cron_remove ;;
        runit | dinit | launchd) mnn::jobs::remove_user_service "$backend" ;;
        *) std::log::warn "$backend: nothing installed by mnn to remove automatically" ;;
      esac
      ;;
    status)
      local name
      for name in "${JOB_NAMES[@]}"; do
        mnn::jobs::read_state "$name"
        printf '%-16s last_run=%s file=%s\n' "$name" "$_MJ_LAST_RUN" "$(mnn::jobs::state_file "$name")"
      done
      ;;
    list)
      for name in "${JOB_NAMES[@]}"; do
        mnn::jobs::job_kind "$name"
        printf '%-16s %s\n' "$name" "$_MJ_KIND"
      done
      ;;
    *) std::cli::usage_die "unknown schedule command: $verb (render, install, remove, status, list)" ;;
  esac
}
