# mnn: update every package manager at once

`mnn` finds the package managers installed on your machine and updates them one after another, or in parallel, from your normal account. It can also run on a schedule: package updates, `git pull` or fetches of your repositories, and `rsync` backups, with a desktop notification when a job finishes.

**Use it when** your machine has several package managers (the system's `dnf` or `apt`, plus `flatpak`, `brew`, `cargo`, `uv`, `npm`, `rustup`…) and you are tired of updating each by hand, or you want updates and backups to happen on their own.

## Quick start

See what it found and what it would do:

```console
$ mnn --list-targets
apt            not installed
dnf            available (dnf, sudo)
snap           available (snap, sudo)
flatpak        available (flatpak, user)
pkg_freebsd    not for linux
...
$ mnn -n uv
INFO  mnn: targets: uv
INFO  mnn: dry run: nothing will be changed
[dry-run] uv: Upgrading uv tools: ~/.local/bin/uv tool upgrade --all
INFO  mnn: Summary: 1 succeeded, 0 failed
```

`mnn -n` without a target does the same for every available target.

Then update everything:

```sh
mnn
```

Or only some targets, or all but some:

```sh
mnn uv cargo             # just these
mnn --skip snap,npm      # everything else
```

Targets that need root (`dnf`, `apt`, `snap`…) run through `sudo` or `doas`, so you'll be asked for your password. `mnn` itself never runs as root and refuses to start as root.

## Targets

A target is one package manager. Without arguments, `mnn` selects every target available on this platform (`auto`). A target counts as available only when its command is found in a trusted place and, for system-level commands, is owned by root and not writable by group or others. `mnn --list-targets` gives the reason for each.

| Kind | Targets |
| --- | --- |
| Linux distributions (need root) | `apt`, `dnf`, `yum`, `zypper`, `pacman`, `apk`, `xbps`, `emerge`, `eopkg`, `snap`, `rpm_ostree`, `transactional`, `nix` (Determinate Nix) |
| Flatpak | `flatpak`: user installations always, the system installation when you are at a terminal |
| BSD and macOS ports (need root) | `pkg_freebsd`, `pkgin`, `pkg_add`, `port` |
| Termux | `pkg_termux` (no root needed) |
| Your account | `brew`, `rustup`, `cargo`, `uv`, `pipx`, `bun`, `pnpm`, `npm`, `conda`, `soar`, `aur` |
| Windows (from Git Bash or MSYS2) | `winget`, `scoop`, `choco`, `msys2` |

Notes:

- **cargo** runs `cargo install-update -a`, which rebuilds only crates with a newer version. It needs [cargo-update](https://github.com/nabijaczleweli/cargo-update) (`cargo install cargo-update`). Without it the target is skipped with a message, because rebuilding every crate on each run is slow and risky.
- **Elevated targets need a terminal.** Without one (in a schedule or over a pipe) they are skipped and logged, because nobody could type the password. Set `mnn.elevate = "never"` to always skip them.
- **Each step has a time limit**, 2 hours by default, so a package manager stuck on a dead network does not hang the run. A stopped step counts as failed and the run goes on. Change it per target with `mnn.target.NAME.timeout` (seconds or a duration like `30min`; `0` turns the limit off). Raise it for targets that build from source.

### Your own targets

Add any updater with `[[mnn.custom]]`:

```toml
[[mnn.custom]]
name = "mytool"
detect = "mytool"                    # the command that must exist (default: name)
command = ["mytool", "self-update"]  # run as given, without a shell
```

Custom targets run as you, never elevated. A name that matches a built-in target is an error.

## Options

| Option | What it does |
| --- | --- |
| `-n`, `--dry-run` | Show each step that would run. Read-only checks still run (for example `apt-get -s -y upgrade` or `port outdated`), as you and never with `sudo`. Nothing is changed, and no lock, log or state is written. |
| `-v`, `--verbose` | Show the package managers' output on the terminal. The log always has it. |
| `-q`, `--quiet` | Print only errors and the final summary. |
| `-P`, `--parallel` | Run user-level targets at the same time, each with its own progress row. Elevated targets still run one by one, because a password prompt needs the terminal. |
| `-j`, `--jobs N` | How many targets run at once with `--parallel` (default 16). |
| `--skip NAME` | Leave a target out. Repeat it, or separate names with commas. |
| `--list-targets` | List every known target and whether it is available, with the reason. |
| `--config FILE` | Read settings from `FILE`. |
| `--color WHEN`, `--no-color` | `auto`, `always` or `never`. |
| `--no-log`, `--disable-log` | Do not write a log. |
| `-c`, `--gen-config` | Write `~/.config/easyutils/mnn.toml` with the defaults. |
| `--self-update`, `--self-uninstall`, `--self-purge` | See [Updating](01-install.md#updating). |
| `-V`, `-h` | Version, help. |

Scheduler options (`--backend`, `--level`, `--root`) are described under [Schedules](#schedules). `--run-job`, `--scheduler` and `--scheduler-all` are used by the installed timers and services; you rarely call them yourself.

## Commands

| Command | What it does |
| --- | --- |
| `mnn [TARGET...]` | Update the given targets, or every available one. |
| `mnn schedule list` | List the configured jobs. |
| `mnn schedule render` | Print the timer units, cron lines or service files that `install` would write. |
| `mnn schedule install` | Write and enable them. |
| `mnn schedule remove` | Undo `install`. |
| `mnn schedule status` | Show when each job last ran. |
| `mnn rollback [RUN]` | Print the commands that would put packages back to the versions of a snapshot. |
| `mnn notify test` | Send a test notification. |

## Configuration

`~/.config/easyutils/mnn.toml`. Write a commented one with `mnn --gen-config`:

```toml
schema = 1

[core]
log = true
log_retention = 14        # days of logs to keep
color = "auto"
on_error = "continue"     # or "stop" after the first failed target

[mnn]
targets = ["auto"]        # or a fixed list, for example ["dnf", "flatpak", "uv"]
parallel = false          # same as -P
jobs = 16                 # same as -j
elevate = "auto"          # "never": skip targets that need sudo or doas

[mnn.target.cargo]
enabled = true            # false leaves the target out of "auto"
args = ["--locked"]       # extra arguments for this target's command
timeout = "2h"            # per-step limit; 0 turns it off
```

All settings:

| Key | Default | Meaning |
| --- | --- | --- |
| `mnn.targets` | `["auto"]` | Targets to update when none are given on the command line. |
| `mnn.parallel` | `false` | Run user-level targets concurrently. |
| `mnn.jobs` | `16` | Concurrency limit for `parallel`. |
| `mnn.elevate` | `"auto"` | `auto` uses `sudo` or `doas` at a terminal; `never` skips elevated targets. |
| `mnn.verbose`, `mnn.quiet` | `false` | Defaults for `-v` and `-q`. |
| `mnn.target.NAME.enabled` | `true` | Include `NAME` in `auto`. |
| `mnn.target.NAME.args` | `[]` | Extra arguments for `NAME`. |
| `mnn.target.NAME.timeout` | `"2h"` | Time limit per step. |
| `mnn.custom` | none | Your own targets (see above). |
| `schedule.*`, `job` | see below | Schedules and jobs. |
| `notify.*` | see below | Notifications. |

The command line wins over the file, and `MNN_CFG_<KEY>` environment variables win over the file too (for example `MNN_CFG_MNN_PARALLEL=true`). Older spellings (`targets`, `parallel` at the top level, `disable-log = true`) still work, with a warning.

## Schedules

`mnn` can run **jobs** on a timer. A job is one of three kinds:

- `mnn`: update targets.
- `vcs`: fetch or pull a repository.
- `rsync`: copy a directory.

```toml
[schedule]
enable = true
randomized_delay_sec = "10min"   # spread start times a little
fixed_random_delay = true        # the same delay every time, not a new one
persistent = true                # catch up on a run missed while the machine was off

[[job]]
name = "updates"
kind = "mnn"
targets = ["uv", "flatpak"]
dates = "Mon,Thu 03:00"

[[job]]
name = "notes"
kind = "vcs"
vcs = "git"                      # git, svn, hg or fossil
path = "~/notes"
operation = "pull"               # or "fetch" (the default)
dates = "hourly"

[[job]]
name = "photos"
kind = "rsync"
source = "~/Pictures/"
destination = "backup:/photos/"
args = ["--exclude=.cache"]
delete = false                   # true mirrors deletions too
dates = "weekly"
```

Preview, then install:

```console
$ mnn schedule list
updates          mnn
notes            vcs
$ mnn schedule render --backend cron
0 3 * * 1,4 '~/.local/bin/mnn' --run-job 'updates' # mnn:updates
0 * * * * '~/.local/bin/mnn' --run-job 'notes' # mnn:notes
$ mnn schedule install
$ mnn schedule status
updates          last_run=0 file=~/.local/state/easyutils/mnn/jobs/updates.state
```

**When jobs run (`dates`).** Accepted values:

- `hourly`, `daily`, `weekly`, `monthly` or `yearly`
- a time, `03:00`
- days and a time, `Mon,Thu 03:00`
- a day of the month and a time, `*-*-15 04:30`
- a documented subset of systemd's `OnCalendar` syntax

Anything else is rejected before anything is written. Backends without timers translate each form where they can.

**Backends.** `--backend` or `schedule.backend` picks one; `auto` finds the right one for the machine:

| Backend | What `install` writes |
| --- | --- |
| `systemd` | One user `mnn.service` that runs every enabled job from one scheduler loop. Add `--level system` (or `schedule.level = "system"`) for system units. |
| `cron` | A block of crontab lines tagged `# mnn:<job>`, so `remove` takes out exactly those. |
| `launchd` | A macOS launch agent. |
| `runit`, `dinit` | User services running `mnn --scheduler`. |
| `openrc`, `sysvinit` | Service scripts, rendered for you to install as root. |
| `schtasks` | Windows scheduled tasks, through bash. |

System-level files are never written by `mnn` itself. Use `--root DIR` to stage them under `DIR/etc` and review them, then copy them into place as root.

**How jobs behave:**

- They run without a terminal, so elevated targets are skipped and logged.
- A `vcs` pull only fast-forwards, and is skipped with a message when the worktree has uncommitted changes. Git runs without hooks and without prompts.
- An `rsync` job never uses `--delete` unless `delete = true`, and refuses options that would run commands or remove the source.
- Each job can be turned off with `enabled = false`.

Per-job keys: `name`, `enabled` (default `true`), `kind` (`mnn`, `vcs`, `rsync`), `dates` (default `daily`), `targets`, `vcs`, `path`, `operation`, `source`, `destination`, `args`, `delete`, `notify.on_success`, `notify.on_failure`.

## Notifications

When a job finishes, `mnn` sends a desktop notification. It uses the first of these it finds: `notify-send`, D-Bus through `gdbus`, `kdialog`, `osascript` (macOS) or `termux-notification`. Check it works with `mnn notify test`.

```toml
[notify]
enable = true
on_success = true
on_failure = true
on_start = false          # also notify when a job starts
on_interactive = false    # also notify for runs you start yourself
backend = "auto"          # or dbus, kdialog, osascript, termux, none
expire_timeout_ms = 8000
app_name = "mnn"
icon = "software-update-available"
```

A job can override `on_success` and `on_failure` with its own `notify.on_success` and `notify.on_failure`. The `NOTIFY_BACKEND` environment variable forces a backend for one run.

## Snapshots and rollback

Before each target runs, `mnn` saves the list of installed packages for the managers that can list them: brew, npm and pnpm (global), uv tools, pipx, cargo, rustup toolchains and user flatpaks. Each run gets a folder in `~/.local/state/easyutils/mnn/snapshots/YYYYMMDD-HHMMSS-PID/`, and the 20 most recent runs are kept. Dry runs save nothing.

When an upgrade breaks something, `mnn rollback` prints the commands that reinstall each npm, uv, pipx or cargo package at the version it had before. It lists only packages whose version has changed since:

```sh
mnn rollback                       # compare with the latest snapshot
mnn rollback 20261224-031500-4211  # or a given run
```

Nothing is installed: you review the commands and run the ones you want. brew, flatpak and rustup have no way to pin a version, so they are listed for you to restore by hand.

## Stopping a run

The first Ctrl+C (or SIGTERM or SIGHUP) asks `mnn` to stop. The step already running finishes, so no package manager is killed halfway through an upgrade, and no further step starts. A second Ctrl+C exits at once. A run stopped like this exits with 130.

## Exit status

- 0: everything succeeded, or there was nothing to do.
- 1: at least one target or job failed. The summary says which.
- 2: usage error.
- 78: configuration error.
- 130: stopped after the current step.
- 143: terminated.

## Files

| Path | What it is |
| --- | --- |
| `~/.config/easyutils/mnn.toml` | Configuration |
| `~/.local/state/easyutils/mnn/mnn-YYYYMMDD.log` | Daily log, with the package managers' full output |
| `~/.local/state/easyutils/mnn/mnn.lock` | Stops two runs at once |
| `~/.local/state/easyutils/mnn/jobs/` | The last run of each scheduled job |
| `~/.local/state/easyutils/mnn/snapshots/` | Package lists before each run |

## Recipes

**Update everything, quickly, every morning by hand.** `mnn -P` runs your user-level managers in parallel. Elevated ones still go one by one.

**Never touch system packages.** Put `elevate = "never"` under `[mnn]`, and leave those to your distribution's own updater.

**Weekly updates while you sleep, with a notification.**

```toml
[schedule]
enable = true

[[job]]
name = "weekly"
kind = "mnn"
targets = ["flatpak", "uv", "cargo", "npm"]
dates = "Sun 03:00"
```

Then `mnn schedule install`. Remember that elevated targets are skipped in schedules.

**Keep a notes repository in sync.** Use a `vcs` job with `operation = "pull"` and `dates = "hourly"`. A dirty worktree is left alone.

**Nightly backup to another machine.** Use an `rsync` job with `destination = "host:/backups/home/"` and `dates = "daily"`.

## Troubleshooting

| Symptom | Cause and fix |
| --- | --- |
| A target says `not installed` but the command exists | It is not in a trusted directory, or, for a system command, not owned by root. `mnn --list-targets` shows the reason. |
| `dnf`, `apt`… are skipped | No terminal to type a password, or `elevate = "never"`. Run `mnn` in a terminal. |
| `cargo` is skipped | Install `cargo-update`: `cargo install cargo-update`. |
| A step is stopped after 2 hours | Raise `mnn.target.NAME.timeout`, for example `"6h"`, for targets that build from source. |
| `another mnn process holds the lock` | Another run, maybe a scheduled job, is active. Wait for it to finish; `mnn schedule status` shows recent job runs. |
| No notification | Run `mnn notify test`. Install `notify-send` (libnotify) or set `notify.backend`. |
| `invalid … mnn.toml` | The message names the key. See [Mistakes are caught early](02-usage.md#mistakes-are-caught-early). |

`mnn` has been run for real on Linux (Fedora). The macOS, BSD, Termux and Windows targets are tested against fixtures only, so please report problems on those systems.

See also `man mnn`.
