# easyutils

Four small command-line tools for everyday chores on Linux, macOS and the BSDs, for anyone who lives in a terminal: project commands, package updates, file renaming and shell switching, in plain Bash with nothing else to install.

[![CircleCI](https://dl.circleci.com/status-badge/img/circleci/stZqvYiNAK17m5zy7ERCb/ADg4SCZYVCtFWS3bb9hYan/tree/main.svg?style=svg)](https://dl.circleci.com/status-badge/redirect/circleci/stZqvYiNAK17m5zy7ERCb/ADg4SCZYVCtFWS3bb9hYan/tree/main) [![Release](https://img.shields.io/github/v/release/farhnkrnapratma/easyutils?sort=semver&include_prereleases)](https://github.com/farhnkrnapratma/easyutils/releases) [![Built with Nix](https://img.shields.io/badge/built_with-Nix-5277C3?logo=nixos&logoColor=white)](https://nixos.org) ![License](https://img.shields.io/badge/license-MIT%20OR%20Apache--2.0-blue)

## Example

Preview how `rnm` would tidy a folder:

```sh
rnm -n ~/tree
```

Output:

```text
INFO  rnm: scanning ~/tree
[rename] ~/tree/Holiday Photos/IMG 0001.JPG -> ~/tree/Holiday Photos/img-0001.jpg
[rename] ~/tree/My Report (Final).docx -> ~/tree/my-report-final.docx
[rename] ~/tree/notes_2024.TXT -> ~/tree/notes-2024.txt
[rename] ~/tree/Holiday Photos -> ~/tree/holiday-photos
INFO  rnm: dry run: 4 rename(s) planned, nothing changed
```

Run it without `-n` to apply the plan, and `rnm --rollback` to put every name back.

## Quick start

You need bash 4.4 or newer (on macOS, `brew install bash` first).

```sh
curl -fsSL https://sh.fkp.my.id/easyutils/install.sh | bash
run -V                       # run (easyutils) 0.1.0-alpha.20270104.1
mkdir demo && cd demo
run --init && run hello      # a project command, from a starter run.toml
mnn -n                       # preview updates for every package manager
```

The installer verifies the release (checksums, and the signature when `gpg` is installed) and installs into `~/.local`. [Install easyutils](docs/01-getting-started/01-install.md) explains each step.

## Features

| Tool | What it does |
| --- | --- |
| `run` | Gives a project short commands (`run test`, `run dev`) that work from any subfolder, and runs several at once. |
| `mnn` | Updates every package manager on the machine, from dnf and apt to flatpak, brew, cargo, uv and npm, with one command or on a schedule. |
| `rnm` | Renames a messy folder to one style (`My Report (Final).docx` → `my-report-final.docx`), and undoes it if you change your mind. |
| `hop` | Gives bash, zsh, fish, nushell, elvish, xonsh, PowerShell and tcsh the same function keys, a shell menu and a startup check. |

- **Nothing to install but Bash.** No Python, Node or compiled runtime; works on Linux, macOS and the BSDs.
- **Same flags everywhere.** `-n` is always a dry run, `-h` help, `-V` version, in every tool.
- **Look before you change.** Every tool can show its full plan first, and changes nothing until you say so.
- **Undo for renames.** `rnm` journals every run, and can roll it back even after a crash.
- **Safe by default.** `run` asks before running a project's commands, no tool runs as root, and installs are signed and checked.
- **One keyboard in every shell.** `hop` binds the same keys in eight shells, in emacs and vi modes.
- **Updates on a timer.** `mnn` schedules package updates, `git pull` and `rsync` backups, with notifications.

## Documentation

The [documentation index](docs/README.md) lists every page. The main sections:

- [Getting started](docs/README.md#getting-started): install, then try each tool once.
- [Guides](docs/README.md#guides): one task per page, for each tool.
- [Reference](docs/README.md#reference): every option, setting and error.
- [Explanation](docs/README.md#explanation): how and why the tools work as they do.

Each tool also has a manual page: `man run`, `man mnn`, `man rnm`, `man hop` and `man easyutils`.

## Contributing, security and license

- Contributing: see [CONTRIBUTING.md](CONTRIBUTING.md).
- Code of conduct: everyone taking part follows the [Code of Conduct](CODE_OF_CONDUCT.md).
- Security: report problems privately as described in [SECURITY.md](SECURITY.md).
- License: dual-licensed under [MIT](LICENSE-MIT) or [Apache 2.0](LICENSE-APACHE), at your option.
