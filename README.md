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

Every tool shares the same flags, XDG paths and exit codes, and has a manual page (`man easyutils`).

## Install

```sh
curl -fsSL https://sh.fkp.my.id/easyutils/install.sh | bash
```

Needs bash 4.4+. The installer checks checksums and the GPG signature; Nix users can run `nix profile install github:farhnkrnapratma/easyutils`.

## Documentation

- [Install](docs/01-install.md): verification, options, updates, uninstall and Nix
- [Usage](docs/02-usage.md): shared conventions and examples

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Report security issues privately as described in [SECURITY.md](SECURITY.md).

## License

Dual-licensed under [MIT](LICENSE-MIT) or [Apache 2.0](LICENSE-APACHE), at your option.
