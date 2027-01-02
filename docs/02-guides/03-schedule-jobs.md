# Schedule updates, pulls and backups with mnn

This guide sets up `mnn` jobs that run on a timer: package updates, a `git pull` of a repository, and an `rsync` backup, each with a desktop notification when it finishes. You describe the jobs in `mnn.toml`, preview what `mnn` would install, install it, and check that the jobs run.

## Before you start

- You have done [Update your package managers with mnn](02-update-packages.md), or at least know which targets you want to update.
- Your system has a scheduler `mnn` supports: systemd (most Linux systems), cron, launchd (macOS), runit, dinit, OpenRC, SysVinit, or Windows Task Scheduler. `mnn` picks the right one by itself, except Windows Task Scheduler: pass `--backend schtasks` or set `backend = "schtasks"` under `[schedule]`.
- For the backup job: `rsync`, and a destination you can reach without a password (for example an SSH key).

## Step 1: Describe the jobs

A **job** is one thing to do on a timer. There are three kinds: `mnn` (update targets), `vcs` (fetch or pull a repository) and `rsync` (copy a folder). Add them to `~/.config/easyutils/mnn.toml` (run `mnn --gen-config` first if you don't have the file):

```toml
schema = 1

[[job]]
name = "updates"
kind = "mnn"
targets = ["uv", "flatpak"]
dates = "Mon,Thu 03:00"

[[job]]
name = "notes"
kind = "vcs"
vcs = "git"
path = "~/notes"
operation = "pull"
dates = "hourly"

[[job]]
name = "photos"
kind = "rsync"
source = "~/Pictures/"
destination = "backup:/photos/"
dates = "weekly"
```

What each job does:

- **updates** runs `mnn uv flatpak` on Mondays and Thursdays at 03:00.
- **notes** pulls `~/notes` every hour. It only fast-forwards, and leaves the repository alone when it has uncommitted changes.
- **photos** copies `~/Pictures/` to the host `backup` once a week. It never deletes anything at the destination unless you add `delete = true`.

`dates` accepts `hourly`, `daily`, `weekly`, `monthly`, `yearly`, a time (`03:00`), days and a time (`Mon,Thu 03:00`) or a day of the month and a time (`*-*-15 04:30`). The [mnn reference](../03-reference/04-mnn.md#when-jobs-run-dates) lists every accepted form.

## Step 2: Check the jobs

List the jobs `mnn` read from the file:

```sh
mnn schedule list
```

Output:

```text
updates          mnn
notes            vcs
photos           rsync
```

A mistake in a job (an unknown key, a `dates` value it cannot translate) stops here with exit status 78, before anything is installed.

## Step 3: Preview what would be installed

`schedule render` prints the scheduler files or lines without writing them. Pick a backend to see it in that form; without `--backend`, `mnn` uses the one it detects:

```sh
mnn schedule render --backend cron
```

Output:

```text
0 3 * * 1,4 '~/.local/bin/mnn' --run-job 'updates' # mnn:updates
0 * * * * '~/.local/bin/mnn' --run-job 'notes' # mnn:notes
0 0 * * 0 '~/.local/bin/mnn' --run-job 'photos' # mnn:photos
```

Each line runs `mnn --run-job NAME` at the job's time, and is tagged `# mnn:NAME` so `mnn` can find it again. With systemd, `mnn` installs one user service, `mnn.service`, that runs every job from a single scheduler loop.

To see exactly what `install` would change, add `-n`:

```sh
mnn -n schedule install --backend cron
```

Output:

```text
[dry-run] crontab would become:

# BEGIN mnn schedule
0 3 * * 1,4 '~/.local/bin/mnn' --run-job 'updates' # mnn:updates
0 * * * * '~/.local/bin/mnn' --run-job 'notes' # mnn:notes
0 0 * * 0 '~/.local/bin/mnn' --run-job 'photos' # mnn:photos
# END mnn schedule
```

Lines of your own in the crontab stay as they are; `mnn` only manages the block between its markers.

## Step 4: Install the schedule

```sh
mnn schedule install
```

This writes the files for your scheduler and enables them, as your user. System-level files (for example systemd system units, OpenRC or SysVinit scripts) are never written by `mnn` itself: stage them with `--root DIR`, review them under `DIR/etc`, and copy them into place as root.

## Step 5: Check that the jobs run

```sh
mnn schedule status
```

Output, before any job has run:

```text
updates          last_run=0 file=~/.local/state/easyutils/mnn/jobs/updates.state
notes            last_run=0 file=~/.local/state/easyutils/mnn/jobs/notes.state
photos           last_run=0 file=~/.local/state/easyutils/mnn/jobs/photos.state
```

`last_run` is the time of the last run, in seconds since 1970, and becomes non-zero after the job's first run. The day's log in `~/.local/state/easyutils/mnn/` has each job's output.

## Step 6: Get a notification

When a job finishes, `mnn` sends a desktop notification. Check that your desktop shows them:

```sh
mnn notify test
```

A notification titled "mnn: notification test" should appear. To see which program `mnn` would use, without sending anything, add `-n`:

```sh
mnn -n notify test
```

Output:

```text
notify-send --app-name=mnn --urgency=low --expire-time=8000 --icon=software-update-available -h string:x-canonical-private-synchronous:mnn-test -- mnn: notification test If you can read this, notifications work.
```

To get notified only about failures, add this to `mnn.toml`:

```toml
[notify]
on_success = false
```

A job can override it with its own `notify.on_success` and `notify.on_failure` keys.

## Change or remove the schedule

After you edit the jobs, run `mnn schedule install` again; it replaces what it installed before. To remove everything it installed:

```sh
mnn schedule remove
```

Uninstalling easyutils with `--self-purge` runs `mnn schedule remove` for you.

## Troubleshooting

| Problem | Cause and fix |
| --- | --- |
| System targets such as `dnf` never update in a job | Jobs run without a terminal, so nobody can type a password, and system targets are skipped (it is in the log). Update those by hand, or with your distribution's own updater. |
| A `vcs` job does nothing | The repository has uncommitted changes, or cannot fast-forward. The log says which. Commit or stash, then wait for the next run. |
| An `rsync` job is refused | `mnn` refuses `rsync` options that could run commands or remove the source. Remove them from `args`. |
| No notification appears | Run `mnn notify test`. Install `notify-send` (libnotify), or set `notify.backend` (see the [reference](../03-reference/04-mnn.md#notify-settings)). |
| `another mnn process holds the lock` | Another `mnn` run (yours, or a job) was still active, so this one stopped instead of running twice. Space the jobs out, or run by hand when no job is due. |
| A `dates` value is rejected | Use one of the forms in the [reference](../03-reference/04-mnn.md#when-jobs-run-dates). |

## Next steps

- [Rename files to one style with rnm](04-rename-files.md): the next guide.
- [mnn reference](../03-reference/04-mnn.md#job-settings): every job key and scheduler option.

---

[← Previous: Update your package managers with mnn](02-update-packages.md) · [Index](../README.md) · [Next: Rename files to one style with rnm →](04-rename-files.md)
