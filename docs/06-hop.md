# hop: one shell menu and one set of keys for every shell

`hop` lets you switch between the shells you have installed from a small menu, and gives all of them the same setup from one file:

- function keys that open the menu, show your bindings or the guide, or run your favourite tools,
- a check at startup that warns when a program you rely on is missing,
- a help screen you can extend with your own notes.

It supports bash, zsh, fish, nushell, elvish, xonsh, PowerShell (`pwsh`) and tcsh.

**Use it when** you use more than one shell (or want to try others) and want the same keys and habits everywhere, or you share a machine setup and want people to have one key that shows them the bindings.

## Quick start

1. Add the integration to your shell's startup file. For bash, append to `~/.bashrc`:

   ```bash
   eval "$(hop init bash)"
   ```

   See [Loading it in each shell](#loading-it-in-each-shell) for the others.

2. Open a new terminal and press **F6** to see the keys:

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

3. Press **F5** (or type `switch-shell`) to open the menu, and pick a shell. Your terminal now runs that shell in place of the old one.

4. Make it yours: `hop --gen-config` writes `~/.config/easyutils/hop.toml` with every setting and a comment for each.

## The menu

```sh
hop                 # draw the menu, print the chosen shell's path
switch-shell        # (from hop init) open the menu and switch to the choice
```

The menu lists the installed shells from `hop.menu.shells`: the default first, then the others A–Z. To pick one:

- press its underlined first letter,
- or move with the arrow keys and press Enter.

Esc cancels. The menu is drawn on the terminal (`/dev/tty`), and only the chosen path goes to standard output, so `hop` works inside `$(…)`. It exits with 1 when you cancel, when there is no terminal, or when fewer than two of the configured shells are installed.

When `switch-shell` replaces your shell, it sets `HOP_SKIP=1` for the new one, so a bash that opens the menu at startup (`bash_start`) does not open it again.

## Loading it in each shell

| Shell | Add this to | Line |
| --- | --- | --- |
| bash | `~/.bashrc` | `eval "$(hop init bash)"` |
| zsh | `~/.zshrc` | `eval "$(hop init zsh)"` |
| fish | `~/.config/fish/config.fish` | `hop init fish \| source` |
| nushell | `env.nu` and `config.nu` | see below |
| elvish | `~/.config/elvish/rc.elv` | `eval (hop init elvish \| slurp)` |
| xonsh | `~/.xonshrc` | `execx($(hop init xonsh))` |
| PowerShell | `$PROFILE` | `hop init pwsh \| Out-String \| Invoke-Expression` |
| tcsh | `~/.tcshrc` | ``eval "`hop init tcsh`"`` |

**nushell** cannot evaluate generated code at startup, so save it once in `env.nu`, then load it in `config.nu`:

```nu
# env.nu
hop init nushell | save -f ($nu.default-config-dir | path join hop.nu)
# config.nu
source ($nu.default-config-dir | path join hop.nu)
```

Put the line **after** the one that turns on vi mode (`set -o vi`, `bindkey -v`, `fish_vi_key_bindings`…), so the keys are bound in the vi keymaps too. The bindings work in emacs and vi modes in every shell.

**Startup cost.** `hop init` adds about 35 ms to opening a shell. It reuses a cached copy of your checked `hop.toml` (see [the config cache](02-usage.md#logs-state-and-the-config-cache)) and runs the startup check in the same process. Use the lines above rather than saving `hop init` output to a file. A saved file never sees your later `hop.toml` changes, and, except in nushell, it no longer runs the startup check.

## Commands

| Command | What it does |
| --- | --- |
| `hop` | Show the menu and print the chosen shell's path. |
| `hop keys` | List the key bindings in a box. `q` or Esc closes it. |
| `hop help [SECTION]` | Show the guide in a pager (`/` searches, `q` quits), or one section: `keys`, `menu`, `programs` or `guide`. |
| `hop check [SHELL]` | Report missing programs on standard error, tagged with `SHELL`. |
| `hop init SHELL` | Print the integration for `bash`, `zsh`, `fish`, `nushell` (or `nu`), `elvish`, `xonsh`, `pwsh` or `tcsh`. |
| `hop switch tcsh` | Used by the tcsh integration: show the menu and print the tcsh line that switches. |

## Options

| Option | What it does |
| --- | --- |
| `--current SHELL` | Mark `SHELL` as the one you are in. `switch-shell` passes this. |
| `--config FILE` | Read settings from `FILE` instead of `~/.config/easyutils/hop.toml`. |
| `-c`, `--gen-config` | Write a default `hop.toml`. |
| `--color WHEN`, `--no-color` | `auto`, `always` or `never`. |
| `-n`, `--dry-run` | With `--gen-config` or `--self-*`, show what would happen. |
| `--no-log` | Accepted for consistency; `hop` keeps no logs. |
| `--self-update`, `--self-uninstall`, `--self-purge` | See [Updating](01-install.md#updating). |
| `-V`, `-h` | Version, help. |

## Key bindings

| Default key | Action | Setting |
| --- | --- | --- |
| F5 | `switch-shell`: open the menu | `hop.keys.menu` |
| F6 | `hop keys`: show the bindings | `hop.keys.keys` |
| F7 | `hop help`: show the guide | `hop.keys.help` |
| F9 | `mnn` | `[hop.commands.mnn]` |
| F10 | `fzf` | `[hop.commands.fzf]` |
| F11 | `lazygit` | `[hop.commands.lazygit]` |
| F12 | `tmux` | `[hop.commands.tmux]` |

A key is `f1`–`f12` or `alt+a`–`alt+z`. An empty key (`menu = ""`) turns that binding off. The same key twice is an error.

The defaults avoid every built-in binding of the eight shells in both modes: F1–F4 and F8 are taken by fish and PowerShell. Alt+letter is the same as Esc then the letter in vi mode, so use it only if you don't use vi mode.

**Your own commands.** Each `[hop.commands.NAME]` binds a key to a command line, which is typed and run as if you had entered it:

```toml
[hop.commands.htop]
key = "f9"
run = "htop"
about = "Show processes"     # the label in hop keys (default "Run htop")

[hop.commands.notes]
key = "alt+n"
run = "nvim ~/notes/today.md"
```

As soon as you list one command of your own, the four defaults (F9–F12) go away, so add back the ones you want. `hop keys` lists bindings in key order: F1 to F12, then Alt with a letter.

## The startup check

Each shell that loads `hop init` checks your programs when it starts:

```text
[bash] lazygit is not installed
[bash] pwsh is not installed
```

Missing **required** programs are shown in red, missing **optional** ones in yellow. Programs that are found print nothing.

```toml
[hop.check]
required = ["mnn", "fzf", "lazygit", "hop"]
optional = ["bash", "fish", "nu", "zsh", "elvish", "xonsh", "pwsh", "tcsh"]
on_start = true          # false: no check when a shell starts

[hop.check.shells.zsh]   # extra entries for one shell only
required = ["~/.zsh/plugins/zsh-autosuggestions"]

[hop.hints]
lazygit = "dnf install lazygit"    # shown next to the warning
```

An entry is:

- a command name (`fzf`),
- a path, where `~` is allowed (`~/.local/bin/tool`),
- or alternatives separated by `|`, any one of which is enough (`nvim|vim|vi`).

To silence the check for one session, set `HOP_QUIET=1` (or `BASHRC_QUIET=1`). Run it by hand with `hop check` or `hop check zsh`.

## The guide

`hop help` (F7) opens a guide in a pager. It covers the keys, the menu and the programs, and ends with your own notes if you set:

```toml
[hop.guide]
file = "hop-guide.txt"   # relative to hop.toml's folder, or an absolute path
```

In that file, lines that start with `# ` become headings:

```text
# Git
Use `lazygit` (F11) for staging hunks; `git town sync` to update branches.

# Servers
ssh prod-1 runs tmux automatically; detach with Ctrl+B d.
```

## Configuration reference

`~/.config/easyutils/hop.toml`. Write a commented one with `hop --gen-config`.

| Key | Default | Meaning |
| --- | --- | --- |
| `hop.menu.shells` | all eight | Shells offered in the menu, when installed. `"nushell"` runs `nu`. |
| `hop.menu.default` | `""` | Listed first and picked by Enter; empty means the first in `shells`. |
| `hop.menu.timeout` | `0` | Seconds before the default is picked; `0` waits forever. |
| `hop.menu.tip` | `true` | Show a random tip above the menu. |
| `hop.menu.bash_start` | `false` | Open the menu when bash starts in a new terminal, unless it was started from another shell or `SHELL_PICKER_DISABLE=1` is set. |
| `hop.keys.menu`, `.keys`, `.help` | `"f5"`, `"f6"`, `"f7"` | Keys for `switch-shell`, `hop keys` and `hop help`. |
| `hop.commands.NAME.key` | none | Key for a command. |
| `hop.commands.NAME.run` | `NAME` | Command line to run (one line). |
| `hop.commands.NAME.about` | `"Run …"` | Label in `hop keys`. |
| `hop.check.required` | `["mnn", "fzf", "lazygit", "hop"]` | Programs reported in red when missing. |
| `hop.check.optional` | the eight shells | Programs reported in yellow when missing. |
| `hop.check.on_start` | `true` | Run the check when a shell starts. |
| `hop.check.shells.SHELL.required`, `.optional` | `[]` | Extra entries for one shell. |
| `hop.hints.NAME` | none | A hint shown next to a missing program. |
| `hop.guide.file` | `""` | A text file appended to `hop help`. |
| `core.color` | `"auto"` | `auto`, `always` or `never`. |

### Environment variables

| Variable | Effect |
| --- | --- |
| `PICK_SHELL_CANDIDATES` | Shells for the menu, space-separated (overrides `hop.menu.shells`). |
| `PICK_SHELL_DEFAULT`, `PICK_SHELL_TIMEOUT` | Override `default` and `timeout`. |
| `PICK_SHELL_TIP=0` | Hide the tip. |
| `HOP_QUIET`, `BASHRC_QUIET` | Any value but `0` silences the startup check. |
| `SHELL_PICKER_DISABLE=1` | Don't open the menu at bash start. |
| `HOP_SKIP` | Set by `switch-shell` for the new shell; you don't need to set it. |
| `NO_COLOR` | Plain output. |

## Recipes

**Open the menu in every new terminal.** Set `bash_start = true` under `[hop.menu]` and use bash as the shell your terminal starts. Shells started from another shell, scripts and `bash -c` are left alone.

**Pick a default after a few seconds.** Use `default = "fish"` and `timeout = 3` to go straight to fish unless you press a key.

**Bind your own tools and drop the defaults.**

```toml
[hop.commands.btop]
key = "f9"
run = "btop"

[hop.commands.yazi]
key = "f10"
run = "yazi"
```

**Check that a dotfiles setup is complete.** List the programs and plugin paths it needs under `[hop.check]`, with `[hop.hints]` saying how to install each. Everyone who loads your config gets a clear list of what is missing.

## Troubleshooting

| Symptom | Cause and fix |
| --- | --- |
| A function key does nothing, or does something else | Your terminal uses it: F10 often opens the menu bar and F11 toggles full screen (GNOME Terminal, Konsole, Windows Terminal). Turn that off in the terminal's settings, or bind the action to another key, for example `menu = "alt+s"`. |
| Keys work in emacs mode but not vi mode | Load `hop init` after the line that turns on vi mode. |
| Keys work outside tmux but not inside | tmux translates function keys for its own `TERM`. Check that `default-terminal` in `~/.tmux.conf` is a `tmux-256color` or `screen-256color` entry your system knows, then reload the shell inside tmux. |
| `hop: easyutils library not found` | The installation is incomplete. Reinstall (see [Install](01-install.md)). |
| `hop.menu.shells: unknown shell` | Use the names `bash`, `fish`, `nushell` (or `nu`), `zsh`, `elvish`, `xonsh`, `pwsh`, `tcsh`. |
| `invalid key '…'` | Keys are `f1`–`f12` or `alt+a`–`alt+z`, in lower case. |
| `key f9 is bound twice` | Two bindings use the same key. Change one, or set it to `""`. |
| The menu exits with status 1 at once | There is no terminal, or fewer than two of `hop.menu.shells` are installed. |
| The startup check is noisy | Move entries from `required` to `optional`, remove them, or set `on_start = false`. |
| nushell doesn't see a change in `hop.toml` | The saved `hop.nu` is regenerated by `env.nu` at the next start, so open a new nushell. |

## Removing hop

Delete the `hop init` line from each shell's startup file, then remove the tool with your installer (`install.sh --exclude hop` keeps the others). Delete `~/.config/easyutils/hop.toml` if you no longer want your settings.

See also `man hop`.
