# First steps with every tool

This tutorial walks you through each tool once: you give a test project a command with `run`, tidy a test folder with `rnm` and undo it, preview updates with `mnn`, and see `hop`'s keys. Nothing on your system changes except two test folders you create and then delete. It takes about ten minutes.

## Before you start

- easyutils is installed and `run -V` prints a version. If not, follow [Install easyutils](01-install.md) first.
- You are in a terminal (not a script), because `run` asks you a question once.

## 1. run: give a project a short command

`run` reads named commands from a `run.toml` file and runs them from anywhere inside the project.

Create a test project and a starter `run.toml`:

```sh
mkdir ~/my-project && cd ~/my-project
run --init
```

Output:

```text
INFO  run: Project config generated: ~/my-project/run.toml
```

Look at what the starter file defines. Run `run` without a target:

```sh
run
```

Output:

```text
Variables (~/my-project/run.toml):
  GREETING = Hello

Targets:
  hello       echo "$GREETING from run"
  hello.loud  echo "$GREETING from run" | tr "[:lower:]" "[:upper:]"
  both        [hello, hello.loud]
```

The file has one variable, `GREETING`, and three targets. A **target** is a name you pass to `run`. `hello.loud` is the `loud` command of the `hello` target, and `both` runs two targets at once.

Now run a target:

```sh
run hello
```

The first time, `run` shows you what the file would run and asks whether you trust it, because a `run.toml` decides which commands run on your machine. Type `y` and press Enter:

```text
~/my-project/run.toml has not been trusted yet. Running it would execute:
  hello: echo "$GREETING from run"
  variable GREETING = Hello
Trust this file and run these commands? [y/N] y
Trusted project file: ~/my-project/run.toml
$ echo "$GREETING from run"
Hello from run
```

`run` remembers your answer until the file changes, so the next `run hello` runs at once.

The `$ …` line is the command `run` started; it goes to standard error, so only `Hello from run` would end up in a file if you redirected the output.

Run both targets at once:

```sh
run both
```

Output:

```text
INFO  run: Running hello hello.loud in parallel; Ctrl+C stops all
hello      | $ echo "$GREETING from run"
hello      | Hello from run
hello.loud | $ echo "$GREETING from run" | tr "[:lower:]" "[:upper:]"
hello.loud | HELLO FROM RUN
```

Each line is labelled with the target that printed it.

## 2. rnm: tidy a folder, then undo it

`rnm` renames everything in a folder to one style, `kebab-case` by default, and keeps a journal so it can put every name back.

Create a messy test folder:

```sh
mkdir -p ~/tree/"Holiday Photos"
touch ~/tree/"Holiday Photos/IMG 0001.JPG" ~/tree/notes_2024.TXT ~/tree/"My Report (Final).docx" ~/tree/README.md
```

Preview the plan with `-n` (dry run). Nothing changes yet:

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

Two things to notice:

- `README.md` is not in the plan. README and LICENSE files, and names that start with a dot, are left alone by default.
- The folder `Holiday Photos` is renamed last, after the file inside it. `rnm` always renames the deepest entries first, so every path in the plan is still valid when its turn comes.

Apply the plan:

```sh
rnm ~/tree
```

The output ends with the journal line:

```text
INFO  rnm: journal 20261224-223133-1975502: 4 renamed, 0 failed
```

Now undo it:

```sh
rnm --rollback
```

Output:

```text
INFO  rnm: rolling back 20261224-223133-1975502 in ~/tree
INFO  rnm: rollback: 4 restored, 0 already original, 0 conflict(s)
```

Every name is back as it was.

## 3. mnn: see what would be updated

`mnn` finds the package managers on your machine and updates them all. In this tutorial you only look; you don't update anything.

List the package managers `mnn` knows and which of them it found:

```sh
mnn --list-targets
```

Output (from a Fedora machine, shortened):

```text
apt            not installed
dnf            available (dnf, sudo)
snap           available (snap, sudo)
flatpak        available (flatpak, user)
pkg_freebsd    not for linux
brew           available (brew, user)
cargo          available (cargo, user)
uv             available (uv, user)
npm            available (npm, user)
...
```

Each package manager is a **target**. `sudo` means it updates system packages and asks for your password; `user` means it updates packages in your own account.

Preview the update for one target with `-n`:

```sh
mnn -n uv
```

Output:

```text
INFO  mnn: targets: uv
INFO  mnn: dry run: nothing will be changed
[dry-run] uv: Upgrading uv tools: ~/.local/bin/uv tool upgrade --all
INFO  mnn: Summary: 1 succeeded, 0 failed
```

Pick a target from your own list. When you are ready to update for real, run `mnn` without `-n`; the [mnn guide](../02-guides/02-update-packages.md) explains it step by step.

## 4. hop: see the keys

`hop` gives all your shells the same function keys and a shell menu. Show the keys it binds:

```sh
hop keys
```

Output:

```text
╭─ Keybinds ───────────────────╮
│  F5    Switch shell          │
│  F6    List key bindings     │
│  F7    Show the shell guide  │
│  F9    Run mnn               │
│  F10   Run fzf               │
│  F11   Run lazygit           │
│  F12   Run tmux              │
╰──────────────────────────────╯
```

The keys work only after you load `hop` in your shell. For bash, add this line to `~/.bashrc` and open a new terminal:

```bash
eval "$(hop init bash)"
```

Then press F6 to see the same box, or F5 to open the shell menu. [Set up hop in your shells](../02-guides/05-set-up-hop.md) has the line for every other shell.

## Clean up

Delete the two test folders:

```sh
rm -r ~/my-project ~/tree
```

## Next steps

You have used every tool once. Pick the guide for what you want to do next:

- [Give a project short commands with run](../02-guides/01-project-commands.md)
- [Update your package managers with mnn](../02-guides/02-update-packages.md)
- [Rename files to one style with rnm](../02-guides/04-rename-files.md)
- [Set up hop in your shells](../02-guides/05-set-up-hop.md)

---

[← Previous: Install easyutils](01-install.md) · [Index](../README.md) · [Next: Give a project short commands with run →](../02-guides/01-project-commands.md)
