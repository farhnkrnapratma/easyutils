# Troubleshooting and FAQ

Problems specific to one tool are in its own page: [run](03-run.md#troubleshooting), [mnn](04-mnn.md#troubleshooting), [rnm](05-rnm.md#troubleshooting), [hop](06-hop.md#troubleshooting). This page covers the rest.

## Installing and running

**`command not found` after installing.**
`~/.local/bin` is not on your `PATH`. Add `export PATH="$HOME/.local/bin:$PATH"` to your shell's startup file and open a new terminal.

**`bash 4.4 or newer is required`.**
macOS ships bash 3.2. Run `brew install bash`; the tools then find `/opt/homebrew/bin/bash` (or `/usr/local/bin/bash`, `/opt/local/bin/bash`) by themselves. You don't need to change your login shell.

**`bash 4.4 or newer is required; run it with bash, not sh or zsh`.**
You started a tool with `sh run …` or `zsh run …`. Run it as a command (`run …`) or with `bash`.

**`… exists and is not from easyutils; move it away or use --force`.**
The installer won't replace a file it did not create, for example an older `run` script in `~/.local/bin`. Move it away, or reinstall with `--force` to move it into `~/.local/share/easyutils/backup/`.

**`easyutils … failed its self-test; kept …`.**
The new version didn't start, so the installer switched back to the one you had. Report it with the output of `bash install.sh --version vX.Y.Z` on the [issue tracker](https://github.com/farhnkrnapratma/easyutils/issues).

**`--self-update` says it is refused.**
The tool runs from a git checkout or the Nix store, which the installer doesn't manage. Use `git pull` or Nix to update those copies.

**`refusing to run as root`.**
The tools never run as root. Run them as your user; `mnn` asks for `sudo` when a package manager needs it.

## Configuration

**`invalid …toml: … unknown setting 'x.y'`** (exit 78).
A typo or a key the tool doesn't know. Compare with the tool's settings table, or start again from `<tool> --gen-config` (after moving the old file away; it never overwrites).

**`configuration is writable by group or others`, `is a symlink`, `is not owned by you`.**
See [Files that are refused](02-usage.md#files-that-are-refused). The usual fix is `chmod go-w ~/.config/easyutils/*.toml`. If you manage dotfiles with symlinks (GNU Stow, home-manager), copy the easyutils files instead, or use `--config FILE` to point at the real file.

**I edited my config but nothing changed.**
Check that you edited `~/.config/easyutils/<tool>.toml` (or `$XDG_CONFIG_HOME/…`), not a project's `run.toml`. The config cache is keyed on the file's exact text, so it is never stale. If you suspect it anyway, delete it: `rm ~/.local/state/easyutils/<tool>/config.cache`.

**An environment variable overrides my file.**
`MNN_CFG_*` and `RNM_CFG_*` win over the file, and for `run`, a variable already set in your environment wins over `run.toml`. Run `env` and look for names that contain `_CFG_`.

## Output and logs

**Where are the logs?**
In `~/.local/state/easyutils/<tool>/`, one file per day (`run-YYYYMMDD.log`, `mnn-YYYYMMDD.log`). `--no-log` or `core.log = false` turns them off.

**There are odd characters like `\e` or `$'…'` in a file name.**
That's on purpose. Control characters in file names and command output are escaped before they reach your terminal, so a crafted name cannot run terminal escape codes.

**I want plain output for a script.**
Use `--no-color` or set `NO_COLOR=1`. Data goes to standard output and messages to standard error, so `tool … 2>/dev/null` leaves only the data.

## Removing everything

`run --self-purge` (or any tool's `--self-purge`) removes:

- the tools,
- the `mnn` schedules,
- `~/.config/easyutils`, `~/.local/state/easyutils` and `~/.cache/easyutils`.

Then delete the `hop init` lines from your shell startup files. See [Uninstalling](01-install.md#uninstalling).

## Getting help

- `TOOL -h` gives a short summary, and `man TOOL` the full reference.
- To report a bug, include `TOOL -V`, your OS, and the command with its output; `-n` output helps too. Open an issue on [GitHub](https://github.com/farhnkrnapratma/easyutils/issues).
- Report security problems privately, as described in [SECURITY.md](../SECURITY.md).
