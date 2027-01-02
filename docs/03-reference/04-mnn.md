# mnn

`mnn` updates the package managers on your machine, and runs scheduled update, `git pull` and `rsync` jobs. This page lists every option, command, target, setting and error. For walkthroughs, see [Update your package managers with mnn](../02-guides/02-update-packages.md) and [Schedule updates, pulls and backups](../02-guides/03-schedule-jobs.md).

## Synopsis

```text
mnn [OPTIONS] [TARGET...]
mnn [OPTIONS] schedule list|render|install|remove|status
mnn [OPTIONS] rollback [RUN]
mnn [OPTIONS] notify test
```

## Options

| Option | Argument | Default | Description | Example |
| --- | --- | --- | --- | --- |
| `-n`, `--dry-run` | none | off | Show each step that would run. Read-only checks still run, as you and never with `sudo`. No lock, log or state is written. | `mnn -n` |
| `-v`, `--verbose` | none | off | Show the package managers' output on screen (it is always in the log). | `mnn -v uv` |
| `-q`, `--quiet` | none | off | Print only errors and the summary. | `mnn -q` |
| `-P`, `--parallel` | none | off | Run targets at the same time: every target starts at once, those that need `sudo` included, unless `-j` or `mnn.jobs` sets a limit. The password is asked once, before the run; without it, system steps are skipped. | `mnn -P` |
| `-j`, `--jobs N` | integer | `0` | At most `N` targets at once with `--parallel`. `0` means no limit. Wins over `mnn.jobs`. | `mnn -P -j 4` |
| `--skip NAME` | target names | none | Leave targets out. Repeat it, or separate names with commas. | `mnn --skip snap,npm` |
| `--list-targets` | none | | List every target and whether it is available, with the reason. | `mnn --list-targets` |
| `--config FILE` | path | `~/.config/easyutils/mnn.toml` | Read settings from `FILE`. | `mnn --config ./mnn.toml -n` |
| `--color WHEN` | `auto`, `always`, `never` | `auto` | Color messages. | `mnn --color never` |
| `--no-color` | none | off | Same as `--color never`. | `mnn --no-color` |
| `--no-log` | none | off | Do not write a log. Alias: `--disable-log`. | `mnn --no-log` |
| `-c`, `--gen-config` | none | | Write a commented `mnn.toml`. Never overwrites. | `mnn -c` |
| `--backend NAME` | backend | `auto` | Scheduler backend for `schedule` commands. | `mnn schedule render --backend cron` |
| `--level LEVEL` | `user`, `system` | `user` | Install user or system scheduler files. | `mnn schedule render --level system` |
| `--root DIR` | path | | Stage system-level scheduler files under `DIR/etc` instead of writing them. | `mnn schedule install --level system --root /tmp/stage` |
| `--self-update`, `--self-uninstall`, `--self-purge` | none | | See [shared options](01-common.md#options-every-tool-accepts). | `mnn --self-update` |
| `-V`, `--version` | none | | Print the version. | `mnn -V` |
| `-h`, `--help` | none | | Print the help. | `mnn -h` |

`--run-job NAME`, `--scheduler NAME` and `--scheduler-all` are used by the installed timers and services. You don't need to call them yourself.

## Commands

| Command | Description | Example |
| --- | --- | --- |
| `mnn [TARGET...]` | Update the given targets, or `auto` (every available target) when none are given. `all` means every known target. | `mnn uv cargo` |
| `schedule list` | List the configured jobs and their kinds. | `mnn schedule list` |
| `schedule render` | Print the timer units, cron lines or service files `install` would write. | `mnn schedule render --backend cron` |
| `schedule install` | Write and enable them. With `-n`, print what would change. | `mnn -n schedule install` |
| `schedule remove` | Undo `install`. | `mnn schedule remove` |
| `schedule status` | Show when each job last ran. | `mnn schedule status` |
| `rollback [RUN]` | Print the commands that would put packages back to the versions of a snapshot. Installs nothing. | `mnn rollback` |
| `notify test` | Send a test notification. With `-n`, print the command instead. | `mnn notify test` |

Example:

```sh
mnn schedule list
```

Output:

```text
updates          mnn
notes            vcs
photos           rsync
```

## Targets

A target is a package manager. A target is available when its command is found in a trusted folder and, for system-level commands, is owned by root and not writable by group or others. `mnn --list-targets` shows the reason for each target.

| Group | Targets | Runs as |
| --- | --- | --- |
| Linux distributions | `apt`, `dnf`, `yum`, `zypper`, `pacman`, `apk`, `xbps`, `emerge`, `eopkg`, `snap`, `rpm_ostree`, `transactional`, `nix` (Determinate Nix) | `sudo` or `doas` |
| Flatpak | `flatpak`: user installations always, the system installation at a terminal | you, and `sudo` for the system installation |
| BSD and macOS ports | `pkg_freebsd`, `pkgin`, `pkg_add`, `port` | `sudo` or `doas` |
| Termux | `pkg_termux` | you |
| Your account | `brew`, `rustup`, `cargo`, `uv`, `pipx`, `bun`, `pnpm`, `npm`, `conda`, `soar`, `aur` | you |
| Windows (Git Bash or MSYS2) | `winget`, `scoop`, `choco`, `msys2` | you |

Notes:

- **cargo** runs `cargo install-update -a`, which rebuilds only crates with a newer version. It needs `cargo-update` (`cargo install cargo-update`); without it the target is skipped with a message.
- **System targets need a terminal**, so a password can be typed. Without one (in a job or a pipe) they are skipped and logged.
- **Each step has a time limit**, 2 hours by default (`mnn.target.NAME.timeout`). A stopped step counts as failed, and the run goes on.

## Settings

`~/.config/easyutils/mnn.toml`. `mnn --gen-config` writes:

```toml
schema = 1

[core]
log = true
log_retention = 14
color = "auto"
on_error = "continue"

[mnn]
targets = ["auto"]
parallel = false
jobs = 0
elevate = "auto"

[mnn.target.cargo]
enabled = true
args = ["--locked"]
timeout = "2h"
```

| Key | Type | Default | Description | Example |
| --- | --- | --- | --- | --- |
| `core.log` | boolean | `true` | Write a daily log with the package managers' full output. | `log = false` |
| `core.log_retention` | integer (days) | `14` | Delete older logs. | `log_retention = 30` |
| `core.color` | string | `"auto"` | `auto`, `always`, `never`. | `color = "never"` |
| `core.on_error` | string | `"continue"` | `stop` ends the run after the first failed target. | `on_error = "stop"` |
| `mnn.targets` | list of strings | `["auto"]` | Targets updated when none are given on the command line. | `targets = ["dnf", "flatpak", "uv"]` |
| `mnn.parallel` | boolean | `false` | Same as `-P`. | `parallel = true` |
| `mnn.jobs` | integer | `0` | Same as `-j`: at most this many targets at once with `--parallel`; `0` means no limit. A negative value is refused (exit 78). | `jobs = 4` |
| `mnn.elevate` | string | `"auto"` | `auto` uses `sudo` or `doas` at a terminal; `never` skips system targets. | `elevate = "never"` |
| `mnn.verbose` | boolean | `false` | Same as `-v`. | `verbose = true` |
| `mnn.quiet` | boolean | `false` | Same as `-q`. | `quiet = true` |
| `mnn.target.NAME.enabled` | boolean | `true` | `false` leaves `NAME` out of `auto`. | `[mnn.target.snap]` `enabled = false` |
| `mnn.target.NAME.args` | list of strings | `[]` | Extra arguments added to the end of each of `NAME`'s update commands. | `args = ["--locked"]` |
| `mnn.target.NAME.timeout` | duration | `"2h"` | Time limit per step: seconds, or a duration such as `30min` or `6h`. `0` turns it off. | `timeout = "6h"` |
| `mnn.custom` | array of tables | none | Your own targets; see below. | |

The command line wins over the file. `MNN_CFG_<KEY>` environment variables win over the file too, and work without one, for example `MNN_CFG_MNN_PARALLEL=true`.

### Custom targets

```toml
[[mnn.custom]]
name = "mytool"
detect = "mytool"
command = ["mytool", "self-update"]
```

| Key | Type | Default | Description | Example |
| --- | --- | --- | --- | --- |
| `name` | string | required | Target name: lowercase letters, digits, `-` and `_`. Must not match a built-in target. | `name = "mytool"` |
| `detect` | string | `name` | Command that must exist for the target to be available. | `detect = "mytool"` |
| `command` | list of strings | required | Command and arguments, run as given without a shell, as you (never elevated). | `command = ["mytool", "self-update"]` |

## Schedule settings

| Key | Type | Default | Description | Example |
| --- | --- | --- | --- | --- |
| `schedule.enable` | boolean | `false` | Accepted so older files still load; it changes nothing. Jobs run once `mnn schedule install` has set them up. | |
| `schedule.backend` | string | `"auto"` | `auto`, `systemd`, `cron`, `runit`, `openrc`, `dinit`, `sysvinit`, `launchd`, `schtasks`. `auto` never picks `schtasks`. `--backend` wins. | `backend = "cron"` |
| `schedule.level` | string | `"user"` | `user` or `system`. `--level` wins. | `level = "system"` |
| `schedule.randomized_delay_sec` | duration | `"10min"` | Spread start times by up to this much. | `randomized_delay_sec = "30min"` |
| `schedule.fixed_random_delay` | boolean | `true` | Use the same random delay every time. | `fixed_random_delay = false` |
| `schedule.persistent` | boolean | `true` | Catch up on a run missed while the machine was off. | `persistent = false` |

### Backends

| Backend | What `schedule install` writes |
| --- | --- |
| `systemd` | One user `mnn.service` that runs every enabled job from one scheduler loop; system units with `--level system`. |
| `cron` | A block of crontab lines between `# BEGIN mnn schedule` and `# END mnn schedule`, each tagged `# mnn:JOB`. |
| `launchd` | A macOS launch agent. |
| `runit`, `dinit` | User services running `mnn --scheduler`. |
| `openrc`, `sysvinit` | Service scripts, rendered for you to install as root. |
| `schtasks` | Windows scheduled tasks, through bash. |

System-level files are never written by `mnn` itself: stage them with `--root DIR` and copy them into place as root.

## Job settings

Each `[[job]]` table is one job.

| Key | Type | Default | Kinds | Description | Example |
| --- | --- | --- | --- | --- | --- |
| `name` | string | required | all | Unique job name. | `name = "updates"` |
| `enabled` | boolean | `true` | all | `false` keeps the job but never runs it. | `enabled = false` |
| `kind` | string | `"mnn"` | all | `mnn`, `vcs` or `rsync`. | `kind = "vcs"` |
| `dates` | string | `"daily"` | all | When the job runs; see below. | `dates = "Mon,Thu 03:00"` |
| `targets` | list of strings | `[]` | mnn | Targets to update. | `targets = ["uv", "flatpak"]` |
| `vcs` | string | `"git"` | vcs | `git`, `svn`, `hg` or `fossil`. | `vcs = "hg"` |
| `path` | string | required | vcs | Repository folder; `~` is allowed. | `path = "~/notes"` |
| `operation` | string | `"fetch"` | vcs | `fetch` or `pull`. A pull only fast-forwards, and is skipped when the worktree has uncommitted changes. | `operation = "pull"` |
| `source` | string | required | rsync | Folder to copy. | `source = "~/Pictures/"` |
| `destination` | string | required | rsync | Where to copy it; a local path or `host:path`. | `destination = "backup:/photos/"` |
| `args` | list of strings | `[]` | rsync | Extra `rsync` options. Options that could run commands or remove the source are refused. | `args = ["--exclude=.cache"]` |
| `delete` | boolean | `false` | rsync | Mirror deletions to the destination. | `delete = true` |
| `notify.on_success` | boolean | `true` | all | Override `notify.on_success` for this job. | `notify.on_success = false` |
| `notify.on_failure` | boolean | `true` | all | Override `notify.on_failure` for this job. | |

Jobs run without a terminal: system targets are skipped and logged, and git runs without hooks and prompts.

### When jobs run (`dates`)

| Form | Example | Meaning |
| --- | --- | --- |
| Keyword | `hourly`, `daily`, `weekly`, `monthly`, `yearly` | At the start of each period. |
| Time | `03:00` | Every day at that time. |
| Days and time | `Mon,Thu 03:00` | On those weekdays at that time. |
| Day of month and time | `*-*-15 04:30` | On the 15th of every month. |
| systemd `OnCalendar` | a documented subset | Translated for other backends where possible. |

A value that cannot be translated for the chosen backend is rejected before anything is written. With `--backend cron`, `Mon,Thu 03:00` becomes:

```text
0 3 * * 1,4 '~/.local/bin/mnn' --run-job 'updates' # mnn:updates
```

## Notify settings

| Key | Type | Default | Description | Example |
| --- | --- | --- | --- | --- |
| `notify.enable` | boolean | `true` | Send notifications when jobs finish. | `enable = false` |
| `notify.on_success` | boolean | `true` | Notify about successful jobs. | `on_success = false` |
| `notify.on_failure` | boolean | `true` | Notify about failed jobs. | |
| `notify.backend` | string | `"auto"` | `auto`, `notify-send`, `dbus`, `kdialog`, `osascript`, `termux` or `none`. `auto` picks `osascript` on macOS and `termux` on Termux, otherwise the first of `notify-send`, `dbus` and `kdialog` that is installed, else `none`. | `backend = "kdialog"` |
| `notify.expire_timeout_ms` | integer | `8000` | How long the notification stays, in milliseconds. | `expire_timeout_ms = 15000` |
| `notify.app_name` | string | `"mnn"` | Application name shown with the notification. | `app_name = "updates"` |
| `notify.icon` | string | `"software-update-available"` | Icon name or path. | `icon = "dialog-information"` |

The `NOTIFY_BACKEND` environment variable forces a backend for one run, for example `NOTIFY_BACKEND=kdialog mnn notify test`.

## Snapshots and rollback

Before each target runs for real, `mnn` saves the list of installed packages for the managers that can list them: brew, npm and pnpm (global), uv tools, pipx, cargo, rustup toolchains and user flatpaks. Each run gets a folder `~/.local/state/easyutils/mnn/snapshots/YYYYMMDD-HHMMSS-PID/`; the 20 most recent are kept. Dry runs save nothing.

`mnn rollback [RUN]` compares the newest snapshot (or `RUN`) with what is installed now, and prints the commands that reinstall each changed npm, pnpm, uv, pipx or cargo package at its earlier version. It installs nothing. brew, flatpak and rustup cannot pin versions, so they are listed for you to restore by hand.

## Stopping

The first Ctrl+C, SIGTERM or SIGHUP lets the running step finish and starts no further step; the run exits with 130. A second Ctrl+C exits at once.

## Exit status

| Code | When |
| --- | --- |
| 0 | Every target or job succeeded, or there was nothing to do. |
| 1 | At least one target or job failed; the summary names them. |
| 2 | Usage error, for example an unknown target. |
| 78 | Invalid or unsafe configuration. |
| 130 | Stopped after the current step. |
| 143 | Terminated. |

## Errors and warnings

| Message | Exit | Fix |
| --- | --- | --- |
| `unknown target: NAME (see --list-targets)` | 2 | Check the name with `mnn --list-targets`. |
| `NAME: not installed, skipped` | 0 | The target's command was not found in a trusted place. |
| `NAME: failed (exit N): STEP` | 1 | The package manager failed. Its output is in the day's log; rerun with `-v` to see it. |
| `another mnn process holds the lock: FILE` | 1 | Another run or job is active. Wait for it. |
| `invalid FILE: FILE: unknown setting 'KEY'` | 78 | Fix the key named in the message. |
| `configuration is writable by group or others: FILE` | 78 | `chmod go-w FILE`. |
| `config already exists, not overwriting: FILE` | 1 | `--gen-config` never overwrites. |
| `--level must be user or system` | 2 | Use `--level user` or `--level system`. |

## Files

| Path | Contents |
| --- | --- |
| `~/.config/easyutils/mnn.toml` | Configuration |
| `~/.local/state/easyutils/mnn/mnn-YYYYMMDD.log` | Daily log, with the package managers' output |
| `~/.local/state/easyutils/mnn/mnn.lock` | Lock that stops two runs at once |
| `~/.local/state/easyutils/mnn/jobs/JOB.state` | The last run of each job |
| `~/.local/state/easyutils/mnn/snapshots/` | Package lists saved before each run |

## See also

- `man mnn`
- [Update your package managers with mnn](../02-guides/02-update-packages.md)
- [Schedule updates, pulls and backups with mnn](../02-guides/03-schedule-jobs.md)

---

[← Previous: run](03-run.md) · [Index](../README.md) · [Next: rnm →](05-rnm.md)
