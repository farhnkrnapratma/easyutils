# Changelog

All notable changes are listed here, newest first. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project follows [Semantic Versioning](https://semver.org).

## [Unreleased]

## [0.1.0-alpha.20270104.1] - 2027-01-04

First release of easyutils: four command-line tools for everyday chores on Linux, macOS and the BSDs, written in plain Bash 4.4+ on one shared library.

### Added

- `run` gives a project short commands from a `run.toml` (`run test`, `run dev`) that work from any subdirectory, and can run several at once. A project file runs only after you trust it, and the prompt first shows every command in the file.
- `mnn` updates every package manager on the machine with one command or on a schedule, with dry runs, parallel updates, snapshots and rollback, and desktop notifications set in `mnn.toml` (`notify.backend`, `notify.app_name`, `notify.icon`, `notify.expire_timeout_ms`). With `-P`, every target starts at once, those that need `sudo` included, unless `-j N` or `mnn.jobs` sets a limit (`0`, the default, means none); the `sudo` password is asked once, before the run. `mnn.target.NAME.args` adds arguments to a target's commands, and `schedule.backend` and `schedule.level` choose the scheduler.
- `rnm` renames the files in a folder to one case style, and journals every run so `rnm --rollback` can undo it. It never replaces an existing file, in a rename or a rollback. Its preview (`-n`) also covers rollbacks, files inside renamed folders included.
- `hop` switches between shells from a menu and gives bash, zsh, fish, nushell, elvish, xonsh, PowerShell and tcsh the same function keys, startup check and help screen, all read from `hop.toml`. The default keys (F5 to F7, F9 to F12) avoid every built-in binding of those shells in emacs and vi modes. `hop init` adds about 35 ms to shell startup.
- One shared command line in every tool (`-h -V -n --no-color --no-log --self-update --self-uninstall --self-purge`), one exit code table, and one layout for files: configuration in `~/.config/easyutils/<tool>.toml`, state and logs in `~/.local/state/easyutils/<tool>/`. `--disable-log` is an alias of `--no-log` everywhere, and `mnn`, `rnm` and `hop` read `core.color`. `MNN_CFG_<KEY>` and `RNM_CFG_<KEY>` environment variables override a setting, with or without a configuration file. `mnn` and `rnm` delete their logs older than `core.log_retention` days.
- Each tool caches its checked configuration in `~/.local/state/easyutils/<tool>/config.cache`, so it starts without parsing the file again. The cache is read as data, never run, and is ignored when it is missing, damaged or writable by anyone else; deleting it is always safe.
- `install.sh` installs signed releases into `~/.local` or system-wide, with `--only` and `--exclude` to pick tools, and handles updates (rolled back when the new version fails its self-test), uninstall and purge, which every tool also runs with `--self-update`, `--self-uninstall` and `--self-purge`, as root for a system-wide install. Each link is replaced in one rename, so `current` and the tool links never go missing during an update, and every change runs under the install lock.
- A Nix flake with the package (and one package per tool), checks, and a development shell.
- Manual pages for each tool and `man easyutils`, and completions for bash, zsh, fish and nushell.
- Protection against hostile input and races: control characters are escaped in every displayed command and log line, scheduled `mnn` jobs validate and quote their paths and run as the owning user, locks and temporary files are free of races and leaks, and configuration files that others can write are refused.
