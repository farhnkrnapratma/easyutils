# Shared conventions

The four tools share one library, so the things below work the same in each. Each tool's own page covers what is different.

## Flags every tool understands

| Flag | Meaning |
| --- | --- |
| `-h`, `--help` | Show a summary of the options. |
| `-V`, `--version` | Print `TOOL (easyutils) VERSION`, for example `rnm (easyutils) 1.0.0`. |
| `-n`, `--dry-run` | Show what would happen and change nothing: no files, locks, logs or journals are written. |
| `--no-color` | Plain output. Same as setting `NO_COLOR=1`. |
| `--no-log` | Do not write a log file (`hop` keeps no logs and accepts it only for consistency). |
| `-c`, `--gen-config` | Write a commented default configuration file. An existing file is never overwritten. |
| `--self-update` | Update easyutils to the latest release (see [Updating](01-install.md#updating)). |
| `--self-uninstall` | Remove easyutils, and keep configuration and logs. |
| `--self-purge` | Remove easyutils with its configuration, logs, state and schedules. |

`mnn`, `rnm` and `hop` also take `--config FILE` to read another configuration file, and `--color WHEN` (`auto`, `always` or `never`). `run` uses `-f FILE` to pick a project file instead (see [run](03-run.md)).

A short flag means the same thing in every tool: `-n` is always a dry run and `-c` always writes a default configuration.

## Configuration files

Each tool reads an optional file:

```text
~/.config/easyutils/run.toml
~/.config/easyutils/mnn.toml
~/.config/easyutils/rnm.toml
~/.config/easyutils/hop.toml
```

(`$XDG_CONFIG_HOME/easyutils/<tool>.toml` when `XDG_CONFIG_HOME` is set.) You don't need one: every setting has a default. To start from the defaults with comments, run:

```console
$ mnn --gen-config
OK    mnn: wrote ~/.config/easyutils/mnn.toml
```

The files are [TOML 1.1](https://toml.io), read by a built-in parser (no Python or other interpreter needed). Keys are `snake_case`, and every file starts with `schema = 1`.

### Settings shared by several tools

| Key | Tools | Default | Meaning |
| --- | --- | --- | --- |
| `core.log` | run, mnn, rnm | `true` | Write a daily log file. `--no-log` turns it off for one run. |
| `core.log_retention` | mnn, rnm | `14` | Days of logs to keep; older ones are deleted. |
| `core.color` | mnn, rnm, hop | `"auto"` | `auto`, `always` or `never`. `--color` and `NO_COLOR` win over it. |
| `core.on_error` | run, mnn | `"continue"` | `continue` or `stop` when one of several parallel commands fails. |

### Mistakes are caught early

An unknown key, a wrong type or a bad value stops the tool with exit status 78 and points at the problem:

```console
$ mnn
ERROR mnn: invalid ~/.config/easyutils/mnn.toml: ~/.config/easyutils/mnn.toml: unknown setting 'mnn.paralel'
```

`--gen-config`, `--version`, `--help` and the `--self-*` options never read the file, so a broken file never stops you from fixing or removing easyutils.

### Files that are refused

A configuration file decides what the tools run, so it is refused (exit 78) when it:

- is a symbolic link,
- is owned by another user,
- or is writable by group or others. One exception: a file that is group-writable for your own private group, which has no other members, is fine.

Fix it with `chmod go-w ~/.config/easyutils/<tool>.toml`. Use a copy instead of a link.

### Overriding a setting from the environment

`mnn` and `rnm` read `MNN_CFG_<KEY>` and `RNM_CFG_<KEY>`, where `<KEY>` is the setting's path in upper case with dots turned into underscores. The environment wins over the file:

```sh
MNN_CFG_MNN_PARALLEL=true mnn       # same as mnn.parallel = true
RNM_CFG_RNM_CASE=snake rnm ~/notes  # same as rnm.case = "snake"
```

## Logs, state and the config cache

Everything a tool writes for itself goes under `~/.local/state/easyutils/<tool>/` (or `$XDG_STATE_HOME/easyutils/<tool>/`):

| File | Written by | What it is |
| --- | --- | --- |
| `<tool>-YYYYMMDD.log` | run, mnn | One log per day: the commands that ran and their exit status (command output only for mnn). |
| `journal/` | rnm | One journal per rename run, used by `--rollback`. |
| `snapshots/`, `jobs/` | mnn | Package lists before each update, and the last run of each scheduled job. |
| `trusted` | run | Content hashes of the `run.toml` files you trusted. |
| `*.lock` | mnn, rnm | Locks that stop two runs at once. |
| `config.cache` | every tool | The checked contents of your config file, so it is not parsed again on every start. |

The directories are created readable only by you.

**The config cache.** Reading and checking a TOML file in pure Bash takes about 100 ms, which you would feel on every new terminal with `hop`. So each tool saves the checked result in `config.cache` the first time and reuses it afterwards. It parses the file again when:

- you edit the file (the cache is keyed on its exact text, not its date),
- the tool learns new settings,
- or you upgrade easyutils.

The cache is read as data, never run as shell code. A cache that is missing, damaged, or writable by anyone else is ignored. Deleting it is always safe:

```sh
rm ~/.local/state/easyutils/*/config.cache
```

## Exit status

| Code | Meaning |
| --- | --- |
| 0 | Success, or nothing to do. |
| 1 | Failure: a command, target, step or job failed (each tool's page has details). |
| 2 | Usage error: unknown option, target or command. |
| 78 | Configuration error: an invalid or unsafe configuration file. |
| 129, 130, 143 | Stopped by SIGHUP, SIGINT (Ctrl+C) or SIGTERM. |

`run` passes on the exit status of the command it ran (see [run](03-run.md#exit-status)).

## Output

- **Standard output is for data** (a list, a path, a plan, command output). Messages and logs go to standard error, so `rnm -n ~/x > plan.txt` captures only the plan.
- **Colours** are used when standard error is a terminal. `NO_COLOR`, `--no-color` and `--color never` turn them off; `--color always` keeps them in a pipe.
- **Untrusted text is made safe.** File names, command lines and messages from other programs have their control characters escaped before they are shown, so a file name cannot change your terminal.

## Safety rules

- **No tool runs as root.** `mnn` uses `sudo` or `doas` only for the package managers that need it, and only when you are at a terminal to type the password.
- **Dry runs are real previews.** `-n` builds the same plan the real run uses. It changes nothing on disk.
- **Temporary files are cleaned up**, even after Ctrl+C.

## Environment variables

| Variable | Effect |
| --- | --- |
| `XDG_CONFIG_HOME` | Where configuration lives (default `~/.config`). Must be an absolute path. |
| `XDG_STATE_HOME` | Where logs, journals, state and caches live (default `~/.local/state`). Must be an absolute path. |
| `NO_COLOR` | Any value turns colours off. |
| `MNN_CFG_*`, `RNM_CFG_*` | Override `mnn` and `rnm` settings (see above). |
