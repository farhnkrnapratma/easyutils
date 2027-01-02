# easyutils documentation

easyutils is four command-line tools that share one library: `run` (project commands), `mnn` (update every package manager), `rnm` (rename files to one style) and `hop` (one shell menu and one set of keys for every shell). Start at the top of this list if you are new; jump to the page you need if you are not.

Every example on these pages was run against easyutils 0.1.0-alpha.20270104.1, and the output is pasted from that run. Paths under your home folder are shortened to `~`, and the timestamp at the start of each log line is left out.

## Getting started

Tutorials: one complete path from nothing to a working result.

| Page | Use this when |
| --- | --- |
| [Install easyutils](01-getting-started/01-install.md) | You don't have easyutils yet and want it installed and checked in five minutes. |
| [First steps with every tool](01-getting-started/02-first-steps.md) | It is installed and you want to try each tool once, safely. |

## Guides

How-to guides: one task per page, steps in order, with troubleshooting at the end.

| Page | Use this when |
| --- | --- |
| [Give a project short commands with run](02-guides/01-project-commands.md) | You want `run test` or `run dev` to work in a project, or to start several commands at once. |
| [Update your package managers with mnn](02-guides/02-update-packages.md) | You want to update dnf, apt, flatpak, brew, cargo, uv, npm and the rest with one command. |
| [Schedule updates, pulls and backups with mnn](02-guides/03-schedule-jobs.md) | You want updates, `git pull` or `rsync` backups to happen on a timer, with a notification. |
| [Rename files to one style with rnm](02-guides/04-rename-files.md) | A folder is full of spaces, capitals and brackets and you want clean names, with a way back. |
| [Set up hop in your shells](02-guides/05-set-up-hop.md) | You want the shell menu, the function keys and the startup check in bash, zsh, fish or another shell. |
| [Update, pick tools or uninstall](02-guides/06-manage-the-install.md) | You want to update, install only some tools, install for all users, use Nix, or remove easyutils. |

## Reference

Every option, setting, command and error, complete and dry.

| Page | Use this when |
| --- | --- |
| [Shared options, files and exit codes](03-reference/01-common.md) | You need the flags, configuration rules, file locations, environment variables or exit codes that every tool shares. |
| [install.sh](03-reference/02-install-sh.md) | You need every installer command and option. |
| [run](03-reference/03-run.md) | You need every `run` option, the `run.toml` syntax or a `run` error message. |
| [mnn](03-reference/04-mnn.md) | You need every `mnn` option, command, target, setting, job key or error message. |
| [rnm](03-reference/05-rnm.md) | You need every `rnm` option, case style, setting or error message. |
| [hop](03-reference/06-hop.md) | You need every `hop` command, option, setting, environment variable or error message. |

## Explanation

Why the tools work the way they do.

| Page | Use this when |
| --- | --- |
| [How easyutils is built](04-explanation/01-design.md) | You want to know what the shared library gives every tool, and why output is split between stdout and stderr. |
| [Configuration and the config cache](04-explanation/02-configuration.md) | You want to know why configuration files are checked so strictly and how the cache keeps startup fast. |
| [Safety: trust, journals and verified installs](04-explanation/03-safety.md) | You want to know how `run` trust, `rnm` rollback and the installer's checks protect you. |

Each tool also has a manual page: `man run`, `man mnn`, `man rnm`, `man hop`, and `man easyutils` for what they share.
