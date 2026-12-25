# Changelog

All notable changes are listed here. The project follows [Semantic Versioning](https://semver.org).

## Unreleased

### Removed

- **Breaking:** `audit` is removed. Its permission report was too narrow to keep in the suite; `find DIR -perm /022` and `chmod` cover it. Updating an install that included it drops it from the installed tool list and removes its links; `--only audit` is now an unknown tool.
- `mnn`: the `notify.on_start` and `notify.on_interactive` settings are removed. They were accepted but never did anything; a configuration that still sets them is refused as an unknown setting (exit 78).

### Changed

- `mnn -P` starts every target at once by default. `mnn.jobs` and `-j` default to `0`, which means no limit; set either to cap how many targets run together. Targets that need `sudo` still run one at a time. Before, the limit was 4 without a configuration file and 16 with one that left out `jobs`.
- `hop init` adds about 35 ms to shell startup instead of about 400 ms: the configuration is no longer parsed twice per shell, helpers no longer fork per key, and the startup check runs inside `hop init` instead of a second `hop` process. If you save the output of `hop init` to a file instead of evaluating it, the startup check no longer runs from that file; nushell's documented setup keeps it.
- Every tool caches its validated configuration in `$XDG_STATE_HOME/easyutils/<tool>/config.cache`, keyed on the file's text, the settings schema and the version. A missing, unsafe or corrupt cache is ignored; delete the file to clear it.

### Fixed

- `mnn -j N` takes effect. The configuration's `mnn.jobs` (or its default) used to replace it, so `-j` never changed anything. A negative `mnn.jobs` is now refused (exit 78) instead of starting no target at all.
- The installer: `purge` takes the install lock before it removes `mnn` schedules, so a purge that meets a running install stops without changing anything. `uninstall` no longer fails when another install starts as it finishes. An update or a same-version `--force` reinstall replaces each link in one rename instead of removing every link first, and a reinstall puts the new copy in its own folder, so `current` and the tool links never go missing while it runs. On FreeBSD, NetBSD and macOS these renames are atomic, as on Linux.
- `mnn -P` runs targets that need `sudo` one at a time, as documented. They used to share the parallel queue, so two system package managers could compete for the same lock or password prompt.
- `MNN_CFG_*` and `RNM_CFG_*` variables take effect without a configuration file, and `MNN_CFG_*` now also sets `core.log`, `mnn.parallel`, `mnn.verbose` and `mnn.quiet`.
- `mnn`: `mnn.target.NAME.args` is added to the end of each of `NAME`'s update commands. It was accepted but ignored.
- `mnn`: `schedule.backend` and `schedule.level` are read from the configuration; `--backend` and `--level` still win. `schedule.enable` is still accepted and still changes nothing; the documentation now says so.
- `rnm` reads `core.color`.
- `hop` accepts `--disable-log`, like the other tools.
- `mnn`: `notify.backend = "notify-send"` is accepted again, and `notify.backend`, `notify.app_name`, `notify.icon` and `notify.expire_timeout_ms` in `mnn.toml` now take effect. `NOTIFY_BACKEND` still overrides the backend for one run.
- `rnm` deletes its logs older than `core.log_retention` days, as `mnn` does.
- `rnm --rollback -n` no longer reports false conflicts for files inside renamed directories.
- The `rnm --rollback` log line names the run ID instead of the run's start time in seconds.

## 1.0.0

First release as easyutils, collecting `run`, `mnn`, `rnm`, `audit` and `hop`.

- One shared `std::` library, one CLI (`-h -V -n --no-color --no-log --self-update --self-uninstall --self-purge`), one exit code table and one XDG layout (`~/.config/easyutils/<tool>.toml`, `~/.local/state/easyutils/<tool>/`); old per-tool files move there on first run.
- `install.sh` installs signed releases with `--only`/`--exclude` tool selection, updates with rollback on a failed self-test, uninstall and purge.
- `hop` replaces the `pick-shell`, `shell-help` and `show-keys` scripts: a shell menu, `hop init` integration for bash, zsh, fish, nushell, elvish, xonsh, PowerShell and tcsh, key bindings, a guide and a startup check, all read from `hop.toml`. The default keys (F5 to F7, F9 to F12) avoid every built-in binding of those shells in emacs and vi modes.
- Nix flake with the package (and per-tool packages), checks, and a development shell with every shell `hop` supports and the tools from `bin/` on `PATH`.
- Security: control characters are escaped in every displayed command and log line; scheduler units validate and quote paths and run as the owning user; locks and temporary files are race- and leak-free; unsafe configuration files are refused.
