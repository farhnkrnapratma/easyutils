# run

`run` runs named commands from the nearest `run.toml`. This page lists every option, the full `run.toml` syntax, the settings file and every error. For a walkthrough, see [Give a project short commands with run](../02-guides/01-project-commands.md).

## Synopsis

```text
run [OPTIONS] TARGET [TARGET...] [--] [ARGS...]
run [OPTIONS]
```

Without a target, `run` lists the variables and targets of the nearest `run.toml`.

## Options

| Option | Argument | Default | Description | Example |
| --- | --- | --- | --- | --- |
| `-n`, `--dry-run` | none | off | Print the variables and the commands that would run, and run nothing. | `run -n verify` |
| `-l`, `--list` | none | on without a target | List variables, with their effective values, and targets. | `run -l` |
| `--targets` | none | | Print each target and its command, separated by a tab. Shell completions use it. | `run --targets \| cut -f1` |
| `-f`, `--file FILE` | path | nearest `run.toml` | Use `FILE` instead of searching. Commands run in `FILE`'s folder. | `run -f ~/other/run.toml build` |
| `-s`, `--set NAME=VALUE` | variable | | Override a variable for this run. Repeat for several. | `run -s APP_ENV=production deploy` |
| `--init` | none | | Create a starter `run.toml` in the current folder. An existing file is left alone. | `run --init` |
| `--trust` | none | off | Trust the project file without asking, then run. For CI and scripts. | `run --trust verify` |
| `--no-log` | none | off | Do not write a log for this run. Alias: `--disable-log`. | `run --no-log test` |
| `--no-color` | none | off | Plain output. | `run --no-color test` |
| `-c`, `--gen-config` | none | | Write `~/.config/easyutils/run.toml`, the personal settings file. | `run -c` |
| `--self-update`, `--self-uninstall`, `--self-purge` | none | | See [shared options](01-common.md#options-every-tool-accepts). | `run --self-update` |
| `-V`, `--version` | none | | Print the version. | `run -V` |
| `-h`, `--help` | none | | Print the help. | `run -h` |

Examples:

```sh
run -n test
```

Output:

```text
[dry-run] APP_ENV=development
[dry-run] test: echo testing in $APP_ENV:
```

```sh
run --targets
```

Output:

```text
test	echo testing in $APP_ENV:
lint	echo lint ok
lint.fix	echo lint fixed
verify	[lint, test]
```

## Targets and arguments on the command line

- `run NAME` runs the `default` command of `[NAME]`; `run NAME.KEY` runs its `KEY` command.
- Several targets run in parallel. Words after the first target that are also targets run too.
- The first word that is not a target, and every word after it, are added to the end of the command as arguments. `--` ends the targets: everything after it is an argument.
- Arguments are accepted only when exactly one command runs.

## run.toml

`run` looks for `run.toml` in the current folder, then in each parent folder. Commands run with the folder that holds the file as their working folder.

```toml
APP_ENV = "development"          # a variable

[test]                           # a target
default = 'bun test'             # run test

[lint]
default = 'bun run lint'         # run lint
fix = 'bun run lint:fix'         # run lint.fix

[verify]
default = ["lint", "test"]       # a group: run verify runs both in parallel
```

### Variables

| Rule | Detail |
| --- | --- |
| Form | `NAME = "value"` at the top level, before any table. |
| Names | Upper case: `A-Z`, `0-9`, `_`. |
| Effect | Set in the environment of every command. |
| Precedence | `--set` wins over your environment, which wins over the file. So the file holds defaults. |
| Refused names | `PATH`, `HOME`, `SHELL`, `IFS`, `CDPATH`, `GLOBIGNORE`, `PS4`, `PROMPT_COMMAND`, `BASH_ENV`, `ENV`, `BASHOPTS`, `SHELLOPTS`, `UID`, `EUID`, `PPID`, `LD_*`, `DYLD_*`: they change how commands run. Refused in the file and with `--set`. |

### Targets

| Rule | Detail |
| --- | --- |
| Form | A table, `[name]`. |
| Names and keys | `A-Z`, `a-z`, `0-9`, `-`, `_`. |
| `default` | Required. The command `run NAME` runs, or a list (a group). |
| Other keys | More commands, run as `run NAME.KEY`. |
| Commands | TOML strings, run by bash (`$BASH -c`): pipes, `&&`, globs and `$VARIABLES` work. Prefer single-quoted literal strings, `'like this'`. |

### Groups

A list instead of a command makes a group. Its entries are target names (`"lint"`) or `NAME.KEY` (`"dev.web"`), and they run in parallel. A group may list other groups. A target that appears more than once runs once.

```toml
[dev]
default = ["dev.web", "dev.api"]
web = 'bun run --cwd apps/web dev'
api = 'bun run --cwd apps/api dev'
```

### File rules

The project file must be a regular file owned by you and not writable by group or others. Symbolic links are refused. It runs only after you trust it; see [Safety: run trust](../04-explanation/03-safety.md#run-trust).

## Running

- **One command** runs in the foreground, attached to your terminal, so interactive programs, colours and Ctrl+C work normally.
- **Several commands** run in parallel. Each output line is prefixed with its target. `exited with status N` is printed for a failed command.
- The `$ …` line before each command goes to standard error; the command's own output is unchanged.
- Ctrl+C or SIGTERM stops every command and the processes it started.

## Settings

`~/.config/easyutils/run.toml` holds your personal settings. It is not a project file. `run --gen-config` writes:

```toml
schema = 1

[core]
log = true
on_error = "continue"
```

| Key | Type | Default | Description | Example |
| --- | --- | --- | --- | --- |
| `core.log` | boolean | `true` | Write `~/.local/state/easyutils/run/run-YYYYMMDD.log`: a header, each command and its exit status (not its output). Listings and `--help` write nothing. | `log = false` |
| `core.on_error` | string | `"continue"` | `stop`: the first failure in a parallel run stops the others. | `on_error = "stop"` |

## Exit status

| Code | When |
| --- | --- |
| the command's status | One command ran. |
| first non-zero status | Several commands ran and at least one failed. |
| 0 | Listing, dry run or `--init` succeeded. |
| 1 | No `run.toml`, untrusted file, refused file or variable, or `--gen-config` found an existing file. |
| 2 | Usage error: unknown option or target, or arguments with several commands. |
| 78 | Invalid settings file. |
| 130, 143 | Stopped by SIGINT or SIGTERM. |

## Errors

| Error | Exit | Fix |
| --- | --- | --- |
| `No run.toml found in DIR or any parent directory. Create one with: run --init` | 1 | `cd` into the project, use `-f`, or run `run --init`. |
| `FILE is not trusted yet. Review it with run --list, then run it once in a terminal, or add --trust.` | 1 | Answer the prompt once in a terminal, or add `--trust`. |
| `Unknown target: NAME (see run --list)` | 2 | Check the name with `run`. |
| `Extra arguments only apply to a single command; 'NAME' runs N` | 2 | Run one target at a time when passing arguments. |
| `Variable NAME cannot be set from run.toml or --set: it changes how commands run.` | 1 | Use another variable name. |
| `Project file is writable by group or others: FILE` | 1 | `chmod go-w FILE`. |
| `Config file is a symlink: FILE` | 1 | Use the real file. |
| `config already exists, not overwriting: FILE` | 1 | `--gen-config` never overwrites. Edit the file, or move it away first. |

## See also

- `man run`
- [Give a project short commands with run](../02-guides/01-project-commands.md)

---

[← Previous: install.sh](02-install-sh.md) · [Index](../README.md) · [Next: mnn →](04-mnn.md)
