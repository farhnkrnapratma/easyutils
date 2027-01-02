# Shared options, files and exit codes

The four tools share one library, so everything on this page works the same in `run`, `mnn`, `rnm` and `hop`. Each tool's own reference page lists what is specific to it.

## Options every tool accepts

| Option | Argument | Default | Description | Example |
| --- | --- | --- | --- | --- |
| `-h`, `--help` | none | | Print a summary of the options and exit. | `rnm -h` |
| `-V`, `--version` | none | | Print `TOOL (easyutils) VERSION` and exit. | `run -V` prints `run (easyutils) 0.1.0-alpha.20270104.1` |
| `-n`, `--dry-run` | none | off | Show what would happen and change nothing: no files, locks, logs or journals are written. In `hop` it applies to `--gen-config` and `--self-*`. | `rnm -n ~/Downloads` |
| `--no-color` | none | off | Plain output, same as `--color never` or `NO_COLOR=1`. | `mnn --no-color` |
| `--no-log` | none | off | Do not write a log file for this run. `--disable-log` is an alias. `hop` keeps no logs and accepts it only for consistency. | `run --no-log test` |
| `-c`, `--gen-config` | none | | Write a commented default configuration file to `~/.config/easyutils/TOOL.toml`. An existing file is never overwritten. | `mnn -c` |
| `--self-update` | none | | Update easyutils to the latest release through the installed installer. | `hop --self-update` |
| `--self-uninstall` | none | | Remove easyutils; keep configuration and logs. | `run --self-uninstall` |
| `--self-purge` | none | | Remove easyutils with its `mnn` schedules, configuration, logs, state and caches. Asks first. | `run --self-purge` |

`mnn`, `rnm` and `hop` also accept:

| Option | Argument | Default | Description | Example |
| --- | --- | --- | --- | --- |
| `--config FILE` | path | `~/.config/easyutils/TOOL.toml` | Read settings from `FILE` instead. | `rnm --config ./rnm.toml -n .` |
| `--color WHEN` | `auto`, `always`, `never` | `auto` | Color messages. `auto` colors only when standard error is a terminal. | `mnn --color always 2>&1 \| less -R` |

`run` uses `-f FILE` to choose a project file instead of `--config` (see the [run reference](03-run.md)).

A short option means the same thing in every tool: `-n` is always a dry run, and `-c` always writes a default configuration.

## Configuration files

| Tool | File |
| --- | --- |
| run | `~/.config/easyutils/run.toml` (personal settings, not a project's `run.toml`) |
| mnn | `~/.config/easyutils/mnn.toml` |
| rnm | `~/.config/easyutils/rnm.toml` |
| hop | `~/.config/easyutils/hop.toml` |

The folder is `$XDG_CONFIG_HOME/easyutils/` when `XDG_CONFIG_HOME` is set. Every file is optional: each setting has a default.

**Format.** [TOML 1.1](https://toml.io), read by a built-in parser. Keys are `snake_case`. `schema = 1` at the top is optional; `--gen-config` writes it.

**Checked before use.** An unknown key, a wrong type or a bad value stops the tool with exit status 78 and names the problem:

```text
ERROR mnn: invalid ~/.config/easyutils/mnn.toml: ~/.config/easyutils/mnn.toml: unknown setting 'mnn.paralel'
```

`--help`, `--version`, `--gen-config` and the `--self-*` options never read the file, so a broken file never stops you from fixing or removing easyutils.

**Refused files.** A configuration file decides what the tools run, so it is refused with exit status 78 when it is a symbolic link, is owned by another user, or is writable by group or others. A file that is group-writable only for your own private group (with no other members) is accepted.

```text
ERROR mnn: configuration is writable by group or others: ~/.config/easyutils/mnn.toml
```

Fix it with `chmod go-w ~/.config/easyutils/TOOL.toml`, and use a copy instead of a link.

## Settings shared by several tools

| Key | Tools | Type | Default | Description | Example |
| --- | --- | --- | --- | --- | --- |
| `core.log` | run, mnn, rnm | boolean | `true` | Write a daily log file. `--no-log` turns it off for one run. | `log = false` |
| `core.log_retention` | mnn, rnm | integer (days) | `14` | Delete logs older than this many days. | `log_retention = 30` |
| `core.color` | mnn, rnm, hop | string | `"auto"` | `auto`, `always` or `never`. `--color` and `NO_COLOR` win over it. | `color = "never"` |
| `core.on_error` | run, mnn, rnm | string | `"continue"` | `continue` or `stop` when one command, target or rename fails. | `on_error = "stop"` |

These keys go in a `[core]` table:

```toml
schema = 1

[core]
log = true
log_retention = 14
```

## Environment variables

| Variable | Tools | Effect | Example |
| --- | --- | --- | --- |
| `XDG_CONFIG_HOME` | all | Folder that holds `easyutils/` with the configuration (default `~/.config`). Must be an absolute path. | `XDG_CONFIG_HOME=/tmp/cfg rnm -c` |
| `XDG_STATE_HOME` | all | Folder for logs, journals, state and caches (default `~/.local/state`). Must be an absolute path. | |
| `NO_COLOR` | all | Any value turns colors off. | `NO_COLOR=1 mnn -n` |
| `MNN_CFG_<KEY>` | mnn | Overrides a setting; `<KEY>` is the setting's path in upper case with dots turned into underscores. Wins over the file, and works without one. | `MNN_CFG_MNN_PARALLEL=true mnn` |
| `RNM_CFG_<KEY>` | rnm | Same, for `rnm`. | `RNM_CFG_RNM_CASE=snake rnm -n ~/notes` |

`run` and `hop` have their own variables; see the [run](03-run.md) and [hop](06-hop.md) references.

## Exit status

| Code | Meaning |
| --- | --- |
| 0 | Success, or nothing to do. |
| 1 | Failure: a command, target, step or job failed, a file is untrusted, or a conflict was found. Each tool's reference has details. |
| 2 | Usage error: unknown option, target, tool or command. |
| 78 | Configuration error: an invalid or unsafe configuration file. |
| 129, 130, 143 | Stopped by SIGHUP, SIGINT (Ctrl+C) or SIGTERM. |

`run` passes on the exit status of the command it ran.

## Output

- **Standard output is for data**: a list, a path, a plan, a command's output. Messages and logs go to standard error. So `rnm -n ~/x > plan.txt` saves only the plan.
- **Message levels** are shown as `INFO`, `OK`, `WARN` and `ERROR`, followed by the tool's name. Dry-run steps start with `[dry-run]`.
- **Untrusted text is made safe.** File names, command lines and other programs' messages have their control characters escaped before they are shown, so a file name cannot send codes to your terminal.

## Files and folders

Installed files (default prefix `~/.local`; `/usr/local` with `--system`):

| Path | Contents |
| --- | --- |
| `bin/run`, `bin/mnn`, `bin/rnm`, `bin/hop` | Links to the current version |
| `share/easyutils/versions/VERSION/` | The installed releases; the current and the previous one are kept |
| `share/easyutils/current` | Link to the active version |
| `share/easyutils/TOOLS` | The selected tools |
| `share/easyutils/MANIFEST` | The links the installer made |
| `share/easyutils/backup/` | Files moved aside by `--force` |
| `share/man/man1/*.1` | Manual pages |
| `share/bash-completion/completions/`, `share/zsh/site-functions/`, `share/fish/vendor_completions.d/` | Shell completions |

Your files:

| Path | Written by | Contents |
| --- | --- | --- |
| `~/.config/easyutils/TOOL.toml` | you, or `TOOL --gen-config` | Configuration |
| `~/.local/state/easyutils/TOOL/TOOL-YYYYMMDD.log` | run, mnn, rnm | One log per day |
| `~/.local/state/easyutils/rnm/journal/` | rnm | One journal per rename run |
| `~/.local/state/easyutils/mnn/jobs/` | mnn | The last run of each scheduled job |
| `~/.local/state/easyutils/mnn/snapshots/` | mnn | Package lists saved before each update |
| `~/.local/state/easyutils/run/trusted` | run | Hashes of the project files you trusted |
| `~/.local/state/easyutils/TOOL/*.lock` | mnn, rnm | Locks that stop two runs at once |
| `~/.local/state/easyutils/TOOL/config.cache` | every tool | The checked configuration, so it is not parsed again on each start |

The state folders are created readable only by you. Deleting a `config.cache` is always safe; [Configuration and the config cache](../04-explanation/02-configuration.md) explains it.

## See also

- `man easyutils`
- [Configuration and the config cache](../04-explanation/02-configuration.md)

---

[← Previous: Update, pick tools or uninstall](../02-guides/06-manage-the-install.md) · [Index](../README.md) · [Next: install.sh →](02-install-sh.md)
