# Give a project short commands with run

This guide sets up `run` in a project: you write a `run.toml` with named commands, run them from any folder in the project, pass arguments, override variables, and start several commands in parallel. Use it when you keep typing the same long commands, or want one entry point that works the same in every project.

## Before you start

- `run` is installed (`run -V` works). See [Install easyutils](../01-getting-started/01-install.md).
- You have a project folder. The examples use `~/my-project`.
- You know the commands you want to name, for example `bun test` or `cargo fmt --check`. The examples use `echo` so you can try them anywhere; put your real commands in their place.

## Step 1: Write run.toml

Create `run.toml` at the root of the project. `run --init` writes a small starter file you can edit; here is a more realistic one written by hand:

```toml
APP_ENV = "development"

[test]
default = 'echo testing in $APP_ENV:'

[lint]
default = 'echo lint ok'
fix = 'echo lint fixed'

[verify]
default = ["lint", "test"]
```

What each part does:

- `APP_ENV = "development"` at the top is a **variable**. It is set in the environment of every command.
- `[test]` is a **target**. Its `default` command runs when you type `run test`.
- `[lint]` has a second command, `fix`, which runs as `run lint.fix`.
- `[verify]` has a list instead of a command. It is a **group**: `run verify` runs `lint` and `test` at the same time.

Use single quotes around commands (`'like this'`) so backslashes and double quotes stay as you wrote them. Commands run with bash, so pipes, `&&` and `$VARIABLES` work.

## Step 2: Check what run sees

Run `run` with no target. It lists the variables, with their effective values, and every target:

```sh
run
```

Output:

```text
Variables (~/my-project/run.toml):
  APP_ENV = development

Targets:
  test      echo testing in $APP_ENV:
  lint      echo lint ok
  lint.fix  echo lint fixed
  verify    [lint, test]
```

`run` finds the file by looking in the current folder, then in each parent folder, so this works from anywhere inside the project.

## Step 3: Trust the file and run a target

```sh
run test
```

The first time, `run` shows every command in the file, with the variables they get, marks with `*` the ones it is about to run, and asks before running them. Your answer trusts the whole file, so read the other commands too:

```text
~/my-project/run.toml has not been trusted yet. Trusting it allows every command below; * marks what runs now:
* test: echo testing in $APP_ENV:
  lint: echo lint ok
  lint.fix: echo lint fixed
  verify: [lint, test]
  variable APP_ENV = development
Trust this file and run the marked commands? [y/N] y
Trusted project file: ~/my-project/run.toml
$ echo testing in $APP_ENV:
testing in development:
```

`run` asks again whenever the file changes, so an edit you did not make never runs silently. [Safety](../04-explanation/03-safety.md#run-trust) explains why.

Commands always run in the folder that holds `run.toml`, wherever you call them from:

```sh
cd ~/my-project/src
run lint.fix
```

Output:

```text
$ echo lint fixed
lint fixed
```

## Step 4: Pass arguments to a command

Words after the target are added to the end of its command:

```sh
run test unit.sh api.sh
```

Output:

```text
$ echo testing in $APP_ENV: unit.sh api.sh
testing in development: unit.sh api.sh
```

If an argument has the same name as a target, put `--` before it, so `run` does not start that target:

```sh
run test -- lint
```

Output:

```text
$ echo testing in $APP_ENV: lint
testing in development: lint
```

Arguments only work when exactly one command runs. With a group, `run` refuses:

```sh
run verify extra
```

Output:

```text
ERROR run: Extra arguments only apply to a single command; 'verify' runs 2
```

## Step 5: Override a variable for one run

The values in `run.toml` are defaults. Change one for a single run with `-s`:

```sh
run -s APP_ENV=production test
```

Output:

```text
$ echo testing in $APP_ENV:
testing in production:
```

A variable that is already set in your environment also wins over the file, so this does the same:

```sh
APP_ENV=production run test
```

To see what would run without running it, add `-n`:

```sh
run -s APP_ENV=production -n test
```

Output:

```text
[dry-run] APP_ENV=production
[dry-run] test: echo testing in $APP_ENV:
```

## Step 6: Run several targets at once

Give several targets, or a group:

```sh
run verify
```

Output:

```text
INFO  run: Running lint test in parallel; Ctrl+C stops all
lint | $ echo lint ok
lint | lint ok
test | $ echo testing in $APP_ENV:
test | testing in development:
```

Each output line starts with its target's name. The commands really run at the same time, so their lines can come in a different order from one run to the next. Ctrl+C stops every command and the processes they started.

When a command fails, `run` tells you which, and exits with its status. With a target `broken` whose command is `echo failing; exit 3`:

```sh
run lint broken
```

Output:

```text
INFO  run: Running lint broken in parallel; Ctrl+C stops all
lint   | $ echo lint ok
lint   | lint ok
broken | $ echo failing; exit 3
broken | failing
broken | exited with status 3
```

`run` exits with 3. The other commands keep running unless you set `core.on_error = "stop"` in `~/.config/easyutils/run.toml` (see the [run reference](../03-reference/03-run.md#settings)).

## Step 7: Use it in scripts, git hooks and CI

Without a terminal, `run` cannot ask you to trust the file, so it refuses:

```sh
run test < /dev/null
```

Output:

```text
ERROR run: ~/my-project/run.toml is not trusted yet. Review it with run --list, then run it once in a terminal, or add --trust.
```

You have two choices:

- Run the target once in a terminal and answer `y`. Hooks on your own machine then work, until the file changes.
- Add `--trust` in places that never have a terminal, such as CI:

  ```sh
  run --trust verify
  ```

A git pre-push hook that runs your checks is one line in `.git/hooks/pre-push`:

```sh
exec run verify
```

## Recipes

**Start a monorepo's dev servers together.**

```toml
[dev]
default = ["dev.web", "dev.api"]
web = 'bun run --cwd apps/web dev'
api = 'bun run --cwd apps/api dev'
```

`run dev` starts both with labeled output; Ctrl+C stops both.

**Run a target of another project** without changing folder: `run -f ~/other/run.toml build`. The command runs in `~/other`.

## Troubleshooting

| Message | Cause and fix |
| --- | --- |
| `No run.toml found in … or any parent directory. Create one with: run --init` | You are outside a project. `cd` into it, use `-f FILE`, or create a file with `run --init`. |
| `… is not trusted yet` | Run the target once in a terminal and answer `y`, or add `--trust`. |
| `Unknown target: nope (see run --list)` | The name is not in the nearest `run.toml`. Run `run` to see what is there, and check you are in the right project. |
| `Extra arguments only apply to a single command` | You passed arguments to a group or to several targets. Run the targets one at a time. |
| `Variable PATH cannot be set from run.toml or --set: it changes how commands run.` | Some variables (`PATH`, `HOME`, `IFS`, `LD_*` and similar) are refused. Use another name. |
| `Project file is writable by group or others` | Run `chmod go-w run.toml`. |
| `Config file is a symlink` | Point `-f` at the real file instead of a link. |
| A variable from `run.toml` has the wrong value | It is set in your environment, which wins. `run` (or `run --list`) shows the value that will be used. |

## Next steps

- [run reference](../03-reference/03-run.md): every option, the full `run.toml` syntax and the settings file.
- [Update your package managers with mnn](02-update-packages.md): the next guide.

---

[← Previous: First steps with every tool](../01-getting-started/02-first-steps.md) · [Index](../README.md) · [Next: Update your package managers with mnn →](02-update-packages.md)
