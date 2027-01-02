# install.sh

`install.sh` installs, updates and removes easyutils. This page lists every command and option. For step-by-step tasks, see [Update, pick tools or uninstall](../02-guides/06-manage-the-install.md).

## Synopsis

```text
install.sh [COMMAND] [OPTIONS]
curl -fsSL https://sh.fkp.my.id/easyutils/install.sh | bash -s -- [COMMAND] [OPTIONS]
```

The installed copy is at `~/.local/share/easyutils/current/install.sh`; the tools' `--self-update`, `--self-uninstall` and `--self-purge` run it. It runs with any bash from 3.2 up, so it works on a stock macOS before you install a newer bash.

## Commands

| Command | Description | Example |
| --- | --- | --- |
| `install` | Install a release. This is the default. Does nothing when the same version and tools are installed, unless you add `--force`. | `bash install.sh` |
| `update` | Install the latest release when it is newer than the installed one. Never goes back to an older release; use `--version` for that. | `bash install.sh update` |
| `uninstall` | Remove easyutils. Configuration, logs and state are kept. | `bash install.sh uninstall` |
| `purge` | Remove easyutils, the `mnn` schedules, and all configuration, logs, state and caches. Asks first, unless `-y`. | `bash install.sh purge -y` |
| `version` | Print the installed version and tools. | `bash install.sh version` prints `0.1.0-alpha.20270104.1 (run mnn rnm hop)` |

## Options

| Option | Argument | Default | Description | Example |
| --- | --- | --- | --- | --- |
| `--version VERSION` | `v0.Y.Z[-alpha.YYYYMMDD.N\|-beta.YYYYMMDD.N\|-rc.YYYYMMDD.N]` | latest | Install this release instead of the latest. | `--version v0.1.0-alpha.20270104.1` |
| `--only TOOL[,TOOL]` | `run`, `mnn`, `rnm`, `hop` | all | Install only these tools. Remembered for later updates. | `--only run,rnm` |
| `--exclude TOOL[,TOOL]` | same | none | Install every tool except these. | `--exclude mnn` |
| `--prefix DIR` | absolute path | `~/.local` | Install under `DIR`. | `--prefix /opt/eu` |
| `--system` | none | off | Install under `/usr/local` for every user. Must run as root. | `sudo bash install.sh --system` |
| `--from-file TARBALL` | path | | Install a downloaded `easyutils-VERSION.tar.gz`. Its checksum files must sit next to it. | `--from-file easyutils-0.1.0-alpha.20270104.1.tar.gz` |
| `--from-dir DIR` | path | | Install from an unpacked release or a git checkout, without verification. | `--from-dir ~/src/easyutils` |
| `--verify-signature` | none | off | Fail when `gpg` is missing, instead of checking checksums only. | `bash install.sh --verify-signature` |
| `--force` | none | off | Install even when the same version is installed, and move files that block a link into `share/easyutils/backup/`. | `--exclude mnn --force` |
| `-n`, `--dry-run` | none | off | Print every change and make none. | `bash install.sh -n` |
| `-y`, `--yes` | none | off | Do not ask before `purge`. | `purge -y` |
| `-q`, `--quiet` | none | off | Print only errors. | `bash install.sh -q` |
| `-h`, `--help` | none | | Show the help. | `bash install.sh -h` |

## What an install does

1. Downloads the release archive and its checksum files (unless `--from-file` or `--from-dir`).
2. If `gpg` is installed, checks the signature on the checksum file against the release key `440D2C6DF110AF257A97C26507723A92A04788B3`, built into the installer and published in [`KEYS`](../../KEYS).
3. Checks the archive with the strongest checksum available: SHA-512, then BLAKE2, then SHA-256. MD5 is never trusted.
4. Unpacks it into `share/easyutils/versions/VERSION/`.
5. Points `share/easyutils/current` at the new version and runs it once as a self-test. If the self-test fails, points `current` back at the previous version and stops.
6. Links the tools, manual pages and completions, records the tool selection, and keeps the current and the previous version, deleting older ones.

## Messages

| Message | Meaning |
| --- | --- |
| `downloading easyutils VERSION` | The download started. |
| `signature ok (SHA512SUMS, key …)` | The checksum file is signed by the release key. |
| `gpg not found; checking checksums only` | `gpg` is missing; the install goes on without the signature check (unless `--verify-signature`). |
| `checksum ok (SHA512SUMS)` | The archive matches the checksum. |
| `installed easyutils VERSION (TOOLS) under PREFIX` | Done. |
| `easyutils VERSION is already installed (TOOLS)` | Nothing to do; add `--force` to install again. |
| `easyutils VERSION is already the latest` | `update` found nothing newer. |
| `add …/bin to PATH, for example: export PATH="…/bin:$PATH"` | Your shell cannot find the tools yet; add the line to your startup file. |
| `removed easyutils VERSION` | `uninstall` or `purge` removed the tools. |
| `removed easyutils configuration, state and cache` | `purge` removed your files too. |
| `another installer started; kept DIR` | `uninstall` finished as another install began; that install keeps `DIR`. |

## Errors

| Error | Exit | Fix |
| --- | --- | --- |
| `unknown tool: NAME (see install.sh --help)` | 2 | Use `run`, `mnn`, `rnm` or `hop`. |
| `invalid version: VALUE` | 1 | Use a release name such as `v0.1.0-alpha.20270104.1`; the installer currently handles 0.x releases, and legacy 1.0.0/2.0.0 installs are replaced. |
| `easyutils needs bash 4.4 or newer (macOS: brew install bash)` | 1 | The tools need bash 4.4; install it first. |
| `checksum mismatch for FILE (SUMS)` | 1 | The download is damaged or changed. Try again; report it if it repeats. |
| `bad signature on SUMS` | 1 | The checksum file is not signed by the release key. Do not install; report it. |
| `the signing key has expired; download a newer installer` | 1 | Get the current `install.sh`. |
| `PATH exists and is not from easyutils; move it away or use --force` | 1 | Move the file, or add `--force`. |
| `easyutils VERSION failed its self-test; kept PREVIOUS` | 1 | The previous version is still active. Report the problem. |
| `another installer is running (remove DIR/.lock if not)` | 1 | Wait for the other install, update, uninstall or purge to finish. If none is running, remove the `.lock` folder. |
| `--system needs root; run it with sudo` | 1 | Run with `sudo`. |
| `refusing to install into a user prefix as root; use --system` | 1 | Run as your own user, or use `--system`. |
| `DIR is not owned by root; a system install would trust its owner` | 1 | Fix the ownership of the folder under `/usr/local`. |

## See also

- [Update, pick tools or uninstall](../02-guides/06-manage-the-install.md)
- [Safety: verified installs](../04-explanation/03-safety.md#verified-installs)

---

[← Previous: Shared options, files and exit codes](01-common.md) · [Index](../README.md) · [Next: run →](03-run.md)
