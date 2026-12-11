# Changelog

All notable changes are listed here. The project follows [Semantic Versioning](https://semver.org).

## 1.0.0

First release as easyutils, collecting `run`, `mnn`, `rnm` and `audit`.

- One shared `std::` library, one CLI (`-h -V -n --no-color --no-log --self-update --self-uninstall --self-purge`), one exit code table and one XDG layout (`~/.config/easyutils/<tool>.toml`, `~/.local/state/easyutils/<tool>/`); old per-tool files move there on first run.
- `install.sh` installs signed releases with `--only`/`--exclude` tool selection, updates with rollback on a failed self-test, uninstall and purge.
- Nix flake with the package (and per-tool packages), development shell and checks.
- Security: control characters are escaped in every displayed command and log line; scheduler units validate and quote paths and run as the owning user; locks and temporary files are race- and leak-free; unsafe configuration files are refused.
