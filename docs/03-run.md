# run: project commands from a run.toml

`run` gives a project short, named commands. You write them once in a `run.toml` at the project root, and then `run test`, `run dev` or `run lint.fix` work from any subdirectory. When you ask for several targets, they run in parallel with labelled output.

**Use it when** you keep typing the same long commands, you want one entry point that works the same for every project (Bun, Cargo, Go, Make, Docker…), or you want to start several dev servers at once. It is a lighter alternative to `make`, `just` or `npm run` that needs only Bash.

## Quick start

```console
$ cd ~/my-project
$ run --init
INFO  run: Project config generated: ~/my-project/run.toml
$ cat run.toml
GREETING = "Hello"

[hello]
default = 'echo "$GREETING from run"'
loud = 'echo "$GREETING from run" | tr "[:lower:]" "[:upper:]"'

[both]
default = ["hello", "hello.loud"]
```

Without a target, `run` lists what the file defines:

```console
$ run
Variables (~/my-project/run.toml):
  GREETING = Hello

Targets:
  hello       echo "$GREETING from run"
  hello.loud  echo "$GREETING from run" | tr "[:lower:]" "[:upper:]"
  both        [hello, hello.loud]
```

The first time you run a target, `run` shows the file and asks you to trust it (see [Trust](#trust)). After that:

```console
$ run hello
$ echo "$GREETING from run"
Hello from run
```

The `$ …` line is the command, printed to standard error before it starts, so `run hello > out.txt` captures only the command's own output.

## Writing run.toml

`run` looks for `run.toml` in the current directory, then in each parent directory. Commands run with the directory that holds `run.toml` as their working directory, so a target does the same thing wherever you call it from.

### Targets

A table is a target. Its `default` key is the command that `run NAME` runs and must be present. Every other key is another command, run as `run NAME.KEY`:

```toml
[lint]
default = 'bun run lint'      # run lint
fix = 'bun run lint:fix'      # run lint.fix

[fmt]
default = 'cargo fmt'         # run fmt
check = 'cargo fmt --check'   # run fmt.check
```

- Target names and keys use `a-z`, `0-9`, `-` and `_`.
- Commands are TOML strings run by bash (`$BASH -c`), so pipes, `&&`, globs and `$VARIABLES` work.
- Prefer single-quoted literal strings, `'like this'`, which keep backslashes and double quotes as they are.

### Groups: run several targets in parallel

Use a list instead of a command, and the listed targets run at the same time:

```toml
[dev]
default = ["dev.web", "dev.api"]
web = 'bun run --cwd apps/web dev'
api = 'bun run --cwd apps/api dev'

[verify]
default = ["lint", "fmt.check", "test"]
```

A list may contain other groups. A target that appears more than once runs once.

### Variables

A top-level `NAME = "value"` sets an environment variable for every command:

```toml
PHASE_ENV = "dev"
PORT = "3000"

[serve]
default = 'phase run --env $PHASE_ENV -- bun run start --port $PORT'
```

- Names are upper case (`A-Z`, `0-9`, `_`).
- A variable already set in your environment keeps its value, so the file only holds defaults. `--set` wins over both. These two lines are the same:

  ```sh
  PHASE_ENV=prod run serve
  run -s PHASE_ENV=prod serve
  ```

- Names that change how commands run are refused, in the file and with `--set`: `PATH`, `HOME`, `IFS`, `BASH_ENV`, `ENV`, `LD_*` and similar.

## Running targets

```sh
run                       # list variables and targets (same as run --list)
run test                  # the default command of [test]
run fmt.check             # another command of [fmt]
run lint test             # two targets, in parallel
run test tests/unit.ts    # extra words are appended to the command
run test -- lint          # -- passes "lint" as an argument, not a target
run -s PORT=4000 serve    # override a variable for this run
run -n verify             # print what would run, run nothing
```

Words after the first target that are also targets run too. The first word that is not a target, and everything after it, is appended to the command as arguments. Arguments are only accepted when exactly one command runs.

### One command or several

- **One command** runs in the foreground with your terminal attached, so interactive programs, colours and Ctrl+C behave normally. Its exit status becomes `run`'s exit status.
- **Several commands** (several targets, or a group) run in parallel. Each output line is prefixed with its target, and `run` exits with the first non-zero status:

  ```console
  $ run both
  INFO  run: Running hello hello.loud in parallel; Ctrl+C stops all
  hello      | $ echo "$GREETING from run"
  hello      | Hello from run
  hello.loud | $ echo "$GREETING from run" | tr "[:lower:]" "[:upper:]"
  hello.loud | HELLO FROM RUN
  ```

  Ctrl+C or SIGTERM stops every command, including the processes they started. With `core.on_error = "stop"` in your configuration, the first failure stops the rest too.

## Trust

`run.toml` decides which commands run, and you might clone a project you have not read. So `run` only runs a project file you have trusted:

- The first time, or after the file changes, `run` shows the file with its commands and asks before running them.
- Without a terminal (in a script or CI), it refuses until you trust the file:

  ```console
  $ run hello < /dev/null
  ERROR run: ~/my-project/run.toml is not trusted yet. Review it with run --list, then run it once in a terminal, or add --trust.
  ```

- `--trust` trusts the file without asking and then runs the target. Use it in CI, or after reading the file.

Trust is a hash of the file's content and path, stored in `~/.local/state/easyutils/run/trusted`, so any edit asks again. Listings (`run`, `--list`, `--targets`) and dry runs never ask, so you can always look before you trust.

For the same reason `run.toml` must be a regular file owned by you and not writable by group or others. Symbolic links are refused.

## Options

| Option | What it does |
| --- | --- |
| `-n`, `--dry-run` | Print the variables and the commands that would run, without running them. |
| `-f`, `--file FILE` | Use `FILE` instead of searching for `run.toml`. Commands run in `FILE`'s directory. |
| `-s`, `--set NAME=VALUE` | Override a variable for this run. Repeat for several. |
| `-l`, `--list` | List variables (with their effective values) and targets. |
| `--targets` | Print each target and its command, tab-separated. Completions use this. |
| `--init` | Create a starter `run.toml` here. An existing file is left alone. |
| `--trust` | Trust the project file without asking, then run. |
| `--no-log`, `--disable-log` | Do not write a log for this run. |
| `--no-color` | Plain output. |
| `-c`, `--gen-config` | Write `~/.config/easyutils/run.toml`, the settings file (not a project file). |
| `--self-update`, `--self-uninstall`, `--self-purge` | See [Updating](01-install.md#updating). |
| `-V`, `-h` | Version, help. |

## Settings

Your personal settings live in `~/.config/easyutils/run.toml`. Don't confuse it with a project's `run.toml`:

```toml
schema = 1

[core]
log = true              # write ~/.local/state/easyutils/run/run-YYYYMMDD.log
on_error = "continue"   # or "stop": the first failure in a group stops the others
```

The log records a header, each command and its exit status, not the command output. Listings and `--help` write no log.

## Exit status

- The command's exit status when one command runs.
- The first non-zero status when several run.
- 1 for configuration and runtime errors (no `run.toml`, untrusted file).
- 2 for usage errors such as an unknown target.
- 130 after Ctrl+C.

## Recipes

**A monorepo dev environment in one command.**

```toml
[dev]
default = ["dev.web", "dev.api", "dev.worker"]
web = 'bun run --cwd apps/web dev'
api = 'bun run --cwd apps/api dev'
worker = 'bun run --cwd apps/worker dev'
```

`run dev` starts all three with labelled output, and Ctrl+C stops all three.

**A pre-push check.**

```toml
[verify]
default = ["lint", "fmt.check", "test"]
```

Then call it from a git hook: `.git/hooks/pre-push` containing `exec run verify`.

**CI.** Use `run --trust verify` in your pipeline, since CI has no terminal to answer the trust prompt.

**Per-environment variables.**

```toml
APP_ENV = "development"

[deploy]
default = './scripts/deploy.sh "$APP_ENV"'
```

```sh
run -s APP_ENV=production deploy
```

**Running a target of another project.** `run -f ~/other/run.toml build` runs it in `~/other`.

## Troubleshooting

| Message | Fix |
| --- | --- |
| `No run.toml found in … or any parent directory` | You are outside a project. `cd` into it, use `-f FILE`, or create one with `run --init`. |
| `… is not trusted yet` | Run the target once in a terminal and answer the prompt, or add `--trust`. |
| `Unknown target: verify (see run --list)` | The target is not in the nearest `run.toml`. `run` lists what is there. Check you are in the right project. |
| `Project file is writable by group or others` | Run `chmod go-w run.toml`. |
| `Project file is a symlink` | Copy the file instead of linking it, or point `-f` at the real file. |
| A variable from `run.toml` is ignored | It is already set in your environment, which wins. Check with `run --list`, which shows effective values. |
| Arguments are refused | Arguments are only accepted when exactly one command runs. Run the targets separately. |

See also `man run`.
