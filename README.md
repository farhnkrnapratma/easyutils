# easyutils

[![CircleCI](https://dl.circleci.com/status-badge/img/circleci/stZqvYiNAK17m5zy7ERCb/ADg4SCZYVCtFWS3bb9hYan/tree/main.svg?style=svg)](https://dl.circleci.com/status-badge/redirect/circleci/stZqvYiNAK17m5zy7ERCb/ADg4SCZYVCtFWS3bb9hYan/tree/main) [![Release](https://img.shields.io/github/v/release/farhnkrnapratma/easyutils?sort=semver)](https://github.com/farhnkrnapratma/easyutils/releases) [![Conventional Commits](https://img.shields.io/badge/Conventional_Commits-1.0.0-fe5196?logo=conventionalcommits&logoColor=white)](https://www.conventionalcommits.org) [![Built with Nix](https://img.shields.io/badge/built_with-Nix-5277C3?logo=nixos&logoColor=white)](https://nixos.org) ![License](https://img.shields.io/badge/license-MIT%20OR%20Apache--2.0-blue)

A collection of small, consistent command-line utilities built on one shared Bash standard library. It currently includes:

| Tool | What it does |
| --- | --- |
| `run` | Runs tasks from the nearest `run.toml`, in parallel when you ask for several. Project files are trusted once, by content hash, before anything runs. |
| `mnn` | Updates system and user package managers (apt, dnf, pacman, brew, nix, flatpak, cargo, npm, uv and more) from a regular account, optionally on a schedule. |
| `rnm` | Renames files and directories to one case style, deepest first, with a journal that makes every run reversible. |
| `audit` | Hardens file permissions in a directory tree and reports unencrypted `.env` files. |
| `hop` | Picks a shell from a menu and sets up bash, zsh, fish, nushell, elvish, xonsh, PowerShell and tcsh around it: key bindings, a guide and a startup check, all from one config file. |

Every tool answers `-h`, `-V`, `-n`, `--no-color` and `--self-update`, writes its configuration to `$XDG_CONFIG_HOME/easyutils/<tool>.toml` and its logs and state to `$XDG_STATE_HOME/easyutils/<tool>/`, and uses the same exit codes: 0 success, 1 failure, 2 usage error, 78 configuration error, 130/143 interrupted. See `man easyutils`.

## Install

```sh
curl -fsSL https://sh.fkp.my.id/easyutils/install.sh | bash
```

The installer needs bash 4.4+ (on macOS: `brew install bash`), installs into `~/.local` and verifies the release:

- the strongest checksum available (SHA-512, BLAKE2 or SHA-256; MD5 is published but never trusted),
- the GPG signature of the checksum file when `gpg` is installed, against the pinned key `440D2C6DF110AF257A97C26507723A92A04788B3` (see [`KEYS`](KEYS)). Add `--verify-signature` to refuse installing without `gpg`.

Pass options after `bash -s --`:

```sh
curl -fsSL https://sh.fkp.my.id/easyutils/install.sh | bash -s -- --only run,rnm      # only some tools
curl -fsSL https://sh.fkp.my.id/easyutils/install.sh | bash -s -- --exclude mnn        # all but some
curl -fsSL https://sh.fkp.my.id/easyutils/install.sh | bash -s -- --version v1.0.0     # a given release
sudo bash install.sh --system                                                         # into /usr/local
```

The tool selection is remembered for `update`. Later, `run --self-update` (or any tool's `--self-update`, `--self-uninstall`, `--self-purge`) calls the installed installer. `install.sh uninstall` keeps your configuration; `install.sh purge` also removes schedules, configuration, logs and state.

Prefer to read before you run? Download `install.sh` and `SHA512SUMS.asc` from the [release](https://github.com/farhnkrnapratma/easyutils/releases), check them with `gpg --verify`, then run `bash install.sh`.

### Nix

```sh
nix run github:farhnkrnapratma/easyutils#run -- --list
nix profile install github:farhnkrnapratma/easyutils
```

The flake's `packages.default` installs all tools; override `tools` to pick some, for example `easyutils.override { tools = [ "run" ]; }`.

## Usage

```sh
run --init && run          # create a starter run.toml and list its targets
run test lint              # run two targets in parallel
mnn -n                     # show which package managers would be updated
mnn schedule install       # install the jobs from ~/.config/easyutils/mnn.toml
rnm -n ~/Downloads         # preview renaming to kebab-case
rnm --rollback last        # undo the last rename
audit -a ~/secrets         # report permission problems without changing them
```

Each tool has a manual page: `man run`, `man mnn`, `man rnm`, `man audit`, `man hop`.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Report security issues privately as described in [SECURITY.md](SECURITY.md).

## License

Dual-licensed under [MIT](LICENSE-MIT) or [Apache 2.0](LICENSE-APACHE), at your option.
