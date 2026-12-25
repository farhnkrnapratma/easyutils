# Update your package managers with mnn

This guide shows you how to update every package manager on your machine with one command: find what `mnn` can update, preview it, run the update, choose which managers to include, and add an updater of your own. Use it when your machine has several package managers (the system's `dnf` or `apt`, plus `flatpak`, `brew`, `cargo`, `uv`, `npm`…) and you are tired of updating each by hand.

## Before you start

- `mnn` is installed (`mnn -V` works). See [Install easyutils](../01-getting-started/01-install.md).
- You use your normal account. `mnn` refuses to run as root; it asks for `sudo` (or `doas`) itself for the package managers that need it.
- You are at a terminal when you update system packages, so you can type your password.

## Step 1: See which package managers mnn found

Each package manager `mnn` knows is a **target**. List them:

```sh
mnn --list-targets
```

Output (from a Fedora machine, shortened):

```text
apt            not installed
dnf            available (dnf, sudo)
snap           available (snap, sudo)
flatpak        available (flatpak, user)
pkg_freebsd    not for linux
brew           available (brew, user)
nix            available (determinate-nixd, sudo)
rustup         available (rustup, user)
cargo          available (cargo, user)
uv             available (uv, user)
pipx           available (pipx, user)
npm            available (npm, user)
...
```

How to read it:

- `available (dnf, sudo)`: found; it updates system packages, so it runs through `sudo` or `doas`.
- `available (uv, user)`: found; it updates packages in your own account, no password needed.
- `not installed`: the command was not found in a trusted place (see [Troubleshooting](#troubleshooting)).
- `not for linux`: the target belongs to another system.

## Step 2: Preview the update

Add `-n` (dry run) to see each step without changing anything:

```sh
mnn -n uv npm
```

Output:

```text
INFO  mnn: targets: uv npm
INFO  mnn: dry run: nothing will be changed
[dry-run] uv: Upgrading uv tools: ~/.local/bin/uv tool upgrade --all
INFO  mnn: npm: simulation reports 0 line(s) of output (read only)

[dry-run] npm: Updating global npm packages: /usr/sbin/npm update -g
INFO  mnn: Summary: 2 succeeded, 0 failed
```

Each `[dry-run]` line is a command the real run would start. For managers that can check for updates without changing anything, `mnn` runs that check (as you, never with `sudo`) and reports it, like the `npm` line above. `mnn -n` without targets previews every available target.

## Step 3: Run the update

```sh
mnn
```

Without targets, `mnn` updates every available target (`auto`), one after another. System targets ask for your password once, through `sudo` or `doas`. Each target prints what it is doing, and the run ends with a summary. Here is a run with two targets, one of which fails:

```text
INFO  mnn: targets: mytool othertool
INFO  mnn: mytool: no reliable native update check; proceeding with update
INFO  mnn: mytool: Running custom command mytool
INFO  mnn: othertool: no reliable native update check; proceeding with update
INFO  mnn: othertool: Running custom command othertool
ERROR mnn: othertool: failed (exit 4): Running custom command othertool
INFO  mnn: Summary: 1 succeeded, 1 failed (othertool)
```

A failed target does not stop the others. `mnn` exits with 1 when any target failed, and the summary names it.

The package managers' own output is not shown, to keep the screen readable. It is always in the day's log, `~/.local/state/easyutils/mnn/mnn-YYYYMMDD.log`:

```text
othertool: cannot reach the server
ERROR   othertool: failed (exit 4): Running custom command othertool
INFO    Summary: 1 succeeded, 1 failed (othertool)
```

To see it on screen as well, add `-v`:

```sh
mnn -v mytool
```

Output:

```text
INFO  mnn: targets: mytool
INFO  mnn: mytool: no reliable native update check; proceeding with update
INFO  mnn: mytool: Running custom command mytool
mytool: 2 packages upgraded
INFO  mnn: Summary: 1 succeeded, 0 failed
```

`-q` does the opposite: only errors and the summary.

## Step 4: Choose which package managers to update

Name the targets you want, or leave some out:

```sh
mnn uv cargo             # only these two
mnn --skip snap,npm      # every available target except these
```

To make a choice permanent, write it in `~/.config/easyutils/mnn.toml`. Create a commented starting file first:

```sh
mnn --gen-config
```

Output:

```text
OK    mnn: wrote ~/.config/easyutils/mnn.toml
```

Then edit it. For example, to update only three targets by default and never touch system packages:

```toml
schema = 1

[mnn]
targets = ["flatpak", "uv", "cargo"]
elevate = "never"
```

`elevate = "never"` skips every target that would need `sudo` or `doas`. The [mnn reference](../03-reference/04-mnn.md#settings) lists every setting.

## Step 5: Update faster in parallel

User-level targets can run at the same time:

```sh
mnn -P
```

Targets that need `sudo` still run one at a time, because system package managers share locks and a password prompt needs the terminal to itself. At a terminal, each parallel target gets its own progress row. Every target starts at once; `-j N` or `jobs = N` under `[mnn]` limits how many run together.

## Step 6 (optional): Add an updater of your own

Any program with an update command can become a target. Add it to `mnn.toml`:

```toml
[[mnn.custom]]
name = "mytool"
command = ["mytool", "self-update"]
```

`command` runs as written, without a shell. The target is available when a command called `mytool` is found; set `detect = "other-name"` if the command to look for has another name. Custom targets always run as you, never through `sudo`.

```sh
mnn mytool
```

Output:

```text
INFO  mnn: targets: mytool
INFO  mnn: mytool: no reliable native update check; proceeding with update
INFO  mnn: mytool: Running custom command mytool
INFO  mnn: Summary: 1 succeeded, 0 failed
```

## Stopping a run

Press Ctrl+C once: the step that is running finishes, so no package manager is stopped halfway through an upgrade, and no further step starts. Press Ctrl+C again to stop at once. A stopped run exits with 130.

## Troubleshooting

| Problem | Cause and fix |
| --- | --- |
| A target says `not installed`, but the command exists | `mnn` trusts a system command only in a trusted system folder, owned by root and not writable by group or others. A user command is found on your `PATH` and must be owned by you or root and not writable by group or others. Install it with your package manager, or add it as a [custom target](#step-6-optional-add-an-updater-of-your-own). |
| `dnf`, `apt` and other system targets are skipped | There is no terminal to type a password (for example in a script), or `elevate = "never"` is set. Run `mnn` in a terminal. |
| `cargo` is skipped | `mnn` updates crates with `cargo install-update`. Install it once: `cargo install cargo-update`. |
| A step is stopped after 2 hours | Each step has a time limit. Raise it for targets that build from source, for example `timeout = "6h"` under `[mnn.target.NAME]`. |
| `another mnn process holds the lock` | Another run, maybe a scheduled job, is active. Wait for it to finish. |
| `unknown target: nope (see --list-targets)` | The name is not a target. Check the spelling with `mnn --list-targets`. |
| `invalid ~/.config/easyutils/mnn.toml: … unknown setting 'mnn.paralel'` | A typo in `mnn.toml`. The message names the key; compare it with the [settings table](../03-reference/04-mnn.md#settings). |

## Next steps

- [Schedule updates, pulls and backups with mnn](03-schedule-jobs.md): let `mnn` run on a timer.
- [mnn reference](../03-reference/04-mnn.md): every option, target and setting.

---

[← Previous: Give a project short commands with run](01-project-commands.md) · [Index](../README.md) · [Next: Schedule updates, pulls and backups with mnn →](03-schedule-jobs.md)
