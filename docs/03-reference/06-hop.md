# hop

`hop` shows a shell menu and sets up every supported shell with the same keys, startup check and guide, all read from `hop.toml`. This page lists every command, option, setting, environment variable and error. For a walkthrough, see [Set up hop in your shells](../02-guides/05-set-up-hop.md).

## Synopsis

```text
hop [OPTIONS] [--current SHELL]
hop keys
hop help [keys|menu|programs|guide]
hop check [SHELL]
hop init SHELL
hop switch tcsh
```

## Commands

| Command | Description | Example |
| --- | --- | --- |
| (none) | Draw the shell menu on the terminal and print the chosen shell's path on standard output. Exits with 1 when cancelled, when there is no terminal, or when fewer than two configured shells are installed. | `exec "$(hop)"` |
| `keys` | List the key bindings in a box. `q` or Esc closes it. | `hop keys` |
| `help [SECTION]` | Show the guide in a pager (`/` searches, `q` quits), or one section: `keys`, `menu`, `programs` or `guide`. | `hop help keys` |
| `check [SHELL]` | Report missing programs on standard error, tagged with `SHELL`. | `hop check zsh` |
| `init SHELL` | Print the integration for `bash`, `zsh`, `fish`, `nushell` (or `nu`), `elvish`, `xonsh`, `pwsh` or `tcsh`. | `hop init fish \| source` |
| `switch tcsh` | Show the menu and print the tcsh line that switches to the choice. Used by the tcsh integration. | |

Example:

```sh
hop help keys
```

Output (the pager shows the same text):

```text
SHELL GUIDE  Q closes, / searches

Key bindings

  F5      Switch shell
  F6      List key bindings
  F7      Show the shell guide
  F9      Run mnn
  F10     Run fzf
  F11     Run lazygit
  F12     Run tmux

  The keys come from [hop.keys] and [hop.commands] in hop.toml and work in
  every shell that loads hop init, in emacs and vi modes.
  switch-shell opens the shell menu from any of those shells.
```

## Options

| Option | Argument | Default | Description | Example |
| --- | --- | --- | --- | --- |
| `--current SHELL` | shell name | | Mark `SHELL` as the one you are in; `switch-shell` passes it. | `hop --current bash` |
| `--config FILE` | path | `~/.config/easyutils/hop.toml` | Read settings from `FILE`. | `hop --config ./hop.toml keys` |
| `-c`, `--gen-config` | none | | Write a commented `hop.toml`. Never overwrites. | `hop -c` |
| `--color WHEN` | `auto`, `always`, `never` | `auto` | Colour output. | `hop --color never check` |
| `--no-color` | none | off | Same as `--color never`. | |
| `--no-log` | none | | Accepted for consistency; `hop` keeps no logs. | |
| `-n`, `--dry-run` | none | off | With `--gen-config` or `--self-*`, show what would happen. | `hop -n --self-uninstall` |
| `--self-update`, `--self-uninstall`, `--self-purge` | none | | See [shared options](01-common.md#options-every-tool-accepts). | |
| `-V`, `--version` | none | | Print the version. | `hop -V` |
| `-h`, `--help` | none | | Print the help. | `hop -h` |

## The integration

| Shell | Startup file | Line |
| --- | --- | --- |
| bash | `~/.bashrc` | `eval "$(hop init bash)"` |
| zsh | `~/.zshrc` | `eval "$(hop init zsh)"` |
| fish | `~/.config/fish/config.fish` | `hop init fish \| source` |
| nushell | `env.nu`, then `config.nu` | `hop init nushell \| save -f ($nu.default-config-dir \| path join hop.nu)`, then `source ($nu.default-config-dir \| path join hop.nu)` |
| elvish | `~/.config/elvish/rc.elv` | `eval (hop init elvish \| slurp)` |
| xonsh | `~/.xonshrc` | `execx($(hop init xonsh))` |
| PowerShell | `$PROFILE` | `hop init pwsh \| Out-String \| Invoke-Expression` |
| tcsh | `~/.tcshrc` | ``eval "`hop init tcsh`"`` |

The integration defines `switch-shell`, binds the keys in emacs and vi modes, and runs the startup check (unless `hop.check.on_start = false`). It reads a cached copy of your checked `hop.toml`, so it adds about 35 ms to shell startup. Evaluate `hop init` at startup instead of saving its output: a saved copy does not see later `hop.toml` changes and, except in nushell, does not run the check.

## Settings

`~/.config/easyutils/hop.toml`. `hop --gen-config` writes a 46-line file with comments that explain its sections and main settings.

| Key | Type | Default | Description | Example |
| --- | --- | --- | --- | --- |
| `hop.menu.shells` | list of strings | `["bash", "fish", "nushell", "zsh", "elvish", "xonsh", "pwsh", "tcsh"]` | Shells offered in the menu, when installed. `"nushell"` runs `nu`. | `shells = ["bash", "fish", "zsh"]` |
| `hop.menu.default` | string | `""` | Listed first and picked by Enter; empty means the first of `shells`. | `default = "fish"` |
| `hop.menu.timeout` | integer (seconds) | `0` | Pick the default after this long; `0` waits. | `timeout = 3` |
| `hop.menu.tip` | boolean | `true` | Show a random tip above the menu. | `tip = false` |
| `hop.menu.bash_start` | boolean | `false` | Open the menu when bash starts in a new terminal (not when started from another shell, or with `SHELL_PICKER_DISABLE=1`). | `bash_start = true` |
| `hop.keys.menu` | key | `"f5"` | Key for `switch-shell`. `""` turns it off. | `menu = "alt+s"` |
| `hop.keys.keys` | key | `"f6"` | Key for `hop keys`. | |
| `hop.keys.help` | key | `"f7"` | Key for `hop help`. | |
| `hop.commands.NAME.key` | key | none | Key that runs the command. | `key = "f9"` |
| `hop.commands.NAME.run` | string | `NAME` | Command line to type and run (one line). | `run = "htop"` |
| `hop.commands.NAME.about` | string | `"Run …"` | Label in `hop keys`. | `about = "Show processes"` |
| `hop.check.required` | list | `["mnn", "fzf", "lazygit", "hop"]` | Programs reported in red when missing. | `required = ["fzf", "nvim\|vim\|vi"]` |
| `hop.check.optional` | list | the eight shells | Programs reported in yellow when missing. | `optional = ["btop"]` |
| `hop.check.on_start` | boolean | `true` | Run the check when a shell starts. | `on_start = false` |
| `hop.check.shells.SHELL.required`, `.optional` | list | `[]` | Extra entries for one shell. | `[hop.check.shells.zsh]` `required = ["~/.zsh/plugins/zsh-autosuggestions"]` |
| `hop.hints.NAME` | string | none | Hint shown after a missing program. | `lazydocker = "brew install lazydocker"` |
| `hop.guide.file` | path | `""` | Text file appended to `hop help`, relative to `hop.toml` unless absolute. Lines starting with `# ` become headings. | `file = "hop-guide.txt"` |
| `core.color` | string | `"auto"` | `auto`, `always`, `never`. | `color = "never"` |

**Keys** are `f1` to `f12` or `alt+a` to `alt+z`, in lower case. Each key may be used once. The four default commands (F9 to F12: `mnn`, `fzf`, `lazygit`, `tmux`) are replaced as soon as you define one command of your own.

**Check entries** are a command name (`fzf`), a path with `~` allowed (`~/.local/bin/tool`), or alternatives separated by `|`, any one of which is enough (`nvim|vim|vi`).

Example of a missing program with a hint:

```text
[bash] lazydocker is not installed (brew install lazydocker)
[bash] btop is not installed
```

## Environment variables

| Variable | Effect |
| --- | --- |
| `PICK_SHELL_CANDIDATES` | Shells for the menu, separated by spaces. Overrides `hop.menu.shells`. |
| `PICK_SHELL_DEFAULT` | Overrides `hop.menu.default`. |
| `PICK_SHELL_TIMEOUT` | Overrides `hop.menu.timeout`. |
| `PICK_SHELL_TIP=0` | Hides the tip. |
| `HOP_QUIET`, `BASHRC_QUIET` | Any value but `0` silences the startup check and `hop check`. |
| `SHELL_PICKER_DISABLE=1` | Does not open the menu at bash start. |
| `HOP_SKIP` | Set by `switch-shell` for the new shell, so the menu does not open twice. You don't set it. |
| `NO_COLOR` | Plain output. |

## Exit status

| Code | When |
| --- | --- |
| 0 | Success. `hop check` exits 0 even when programs are missing. |
| 1 | The menu was cancelled, has no terminal, or has fewer than two shells; `--gen-config` found an existing file. |
| 2 | Usage error, for example an unknown shell for `hop init`. |
| 78 | Invalid configuration, for example an invalid or duplicate key. |

## Errors

| Error | Exit | Fix |
| --- | --- | --- |
| `the menu needs a terminal` | 1 | Run the menu from an interactive shell. |
| `unknown shell: NAME (known: bash fish nushell zsh elvish xonsh pwsh tcsh)` | 2 | Use a listed name. |
| `invalid key 'KEY' for 'ACTION': use f1 to f12 or alt+a to alt+z` | 78 | Use a supported key. |
| `key KEY is bound twice: ACTION and ACTION` | 78 | Change one of them, or set it to `""`. |
| `config already exists, not overwriting: FILE` | 1 | `--gen-config` never overwrites. |
| `easyutils library not found` | 1 | The install is incomplete; install again. |

## See also

- `man hop`
- [Set up hop in your shells](../02-guides/05-set-up-hop.md)

---

[← Previous: rnm](05-rnm.md) · [Index](../README.md) · [Next: How easyutils is built →](../04-explanation/01-design.md)
