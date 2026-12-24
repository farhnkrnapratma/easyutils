# easyutils

[![CircleCI](https://dl.circleci.com/status-badge/img/circleci/stZqvYiNAK17m5zy7ERCb/ADg4SCZYVCtFWS3bb9hYan/tree/main.svg?style=svg)](https://dl.circleci.com/status-badge/redirect/circleci/stZqvYiNAK17m5zy7ERCb/ADg4SCZYVCtFWS3bb9hYan/tree/main) [![Release](https://img.shields.io/github/v/release/farhnkrnapratma/easyutils?sort=semver)](https://github.com/farhnkrnapratma/easyutils/releases) [![Conventional Commits](https://img.shields.io/badge/Conventional_Commits-1.0.0-fe5196?logo=conventionalcommits&logoColor=white)](https://www.conventionalcommits.org) [![Built with Nix](https://img.shields.io/badge/built_with-Nix-5277C3?logo=nixos&logoColor=white)](https://nixos.org) ![License](https://img.shields.io/badge/license-MIT%20OR%20Apache--2.0-blue)

Four small command-line tools for everyday chores on Linux, macOS and the BSDs. They are plain Bash, so they need no runtime to install, and they all share one library, so their flags, config files and exit codes work the same way.

| Tool | Use it when you want to… | Guide |
| --- | --- | --- |
| `run` | give a project short commands (`run test`, `run dev`) that work from any subdirectory, and run several at once | [docs/03-run.md](docs/03-run.md) |
| `mnn` | update every package manager on the machine with one command, or on a schedule: 34 are built in, from dnf and apt to brew, flatpak, cargo, uv and npm | [docs/04-mnn.md](docs/04-mnn.md) |
| `rnm` | rename a messy folder (`My Report (Final).docx`) to one style (`my-report-final.docx`), and undo it if you change your mind | [docs/05-rnm.md](docs/05-rnm.md) |
| `hop` | switch between shells from a menu, and get the same function keys, startup check and help screen in bash, zsh, fish, nushell, elvish, xonsh, PowerShell and tcsh | [docs/06-hop.md](docs/06-hop.md) |

## Install

```sh
curl -fsSL https://sh.fkp.my.id/easyutils/install.sh | bash
```

This installs all four tools into `~/.local` and verifies the release first (checksums and, if `gpg` is installed, the signature). You need bash 4.4 or newer; on macOS, `brew install bash` first. To install only some tools, use other releases or system-wide installs, read before you run, or install with Nix, see [docs/01-install.md](docs/01-install.md).

Check that it worked:

```console
$ run -V
run (easyutils) 1.0.0
```

If the command is not found, add `~/.local/bin` to your `PATH` (the installer tells you how).

## A one-minute tour

```sh
# run: create a starter run.toml, list its targets, run one
cd ~/my-project && run --init && run && run hello

# mnn: see what would be updated, then update everything
mnn -n
mnn

# rnm: preview kebab-case names for a folder, apply them, undo
rnm -n ~/Downloads
rnm ~/Downloads
rnm --rollback

# hop: add the integration to ~/.bashrc, then press F5 in a new terminal
echo 'eval "$(hop init bash)"' >> ~/.bashrc
```

Every tool answers `-h` (help), `-V` (version) and `-n` (dry run: show what would happen, change nothing), and has a manual page: `man run`, `man mnn`, `man rnm`, `man hop`, and `man easyutils` for what they share.

## Documentation

| Page | What is in it |
| --- | --- |
| [Install, update and uninstall](docs/01-install.md) | Installer options, verification, picking tools, updating, removing, Nix, shell completions |
| [Shared conventions](docs/02-usage.md) | The flags, config files, logs, exit codes and safety rules all tools share |
| [run](docs/03-run.md) | `run.toml` format, targets, parallel runs, variables, trust, recipes |
| [mnn](docs/04-mnn.md) | Targets, dry runs, parallel updates, schedules and jobs, snapshots and rollback, notifications |
| [rnm](docs/05-rnm.md) | Case styles, filters, the plan, journals, rollback, history |
| [hop](docs/06-hop.md) | Shell integration for eight shells, the menu, key bindings, the startup check, the guide |
| [Troubleshooting and FAQ](docs/07-faq.md) | Common errors and how to fix them |

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Report security issues privately as described in [SECURITY.md](SECURITY.md).

## License

Dual-licensed under [MIT](LICENSE-MIT) or [Apache 2.0](LICENSE-APACHE), at your option.
