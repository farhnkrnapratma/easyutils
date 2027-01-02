# Set up hop in your shells

This guide loads `hop` in your shells, so that every shell gets the same function keys, a shell menu, a startup check for the programs you rely on, and a help screen. Then it shows you how to bind your own tools and tune the check. `hop` works in bash, zsh, fish, nushell, elvish, xonsh, PowerShell (`pwsh`) and tcsh.

## Before you start

- `hop` is installed (`hop -V` works). See [Install easyutils](../01-getting-started/01-install.md).
- You know which shells you use, and where each keeps its startup file.

## Step 1: Load hop in your shell

`hop init SHELL` prints the code that sets up the keys and the check for that shell. Your shell's startup file evaluates it each time a shell starts. Add the line for your shell:

| Shell | Add to | Line |
| --- | --- | --- |
| bash | `~/.bashrc` | `eval "$(hop init bash)"` |
| zsh | `~/.zshrc` | `eval "$(hop init zsh)"` |
| fish | `~/.config/fish/config.fish` | `hop init fish \| source` |
| elvish | `~/.config/elvish/rc.elv` | `eval (hop init elvish \| slurp)` |
| xonsh | `~/.xonshrc` | `execx($(hop init xonsh))` |
| PowerShell | `$PROFILE` | `hop init pwsh \| Out-String \| Invoke-Expression` |
| tcsh | `~/.tcshrc` | ``eval "`hop init tcsh`"`` |
| nushell | `env.nu` and `config.nu` | see below |

nushell cannot evaluate generated code at startup, so save it from `env.nu` and load it in `config.nu`:

```nu
# env.nu
hop init nushell | save -f ($nu.default-config-dir | path join hop.nu)
# config.nu
source ($nu.default-config-dir | path join hop.nu)
```

If you use vi mode, put the `hop init` line **after** the line that turns it on (`set -o vi`, `bindkey -v`, `fish_vi_key_bindings`…), so the keys are bound in the vi keymaps too.

Curious what it adds? For bash, the integration is 32 lines. It starts like this:

```sh
hop init bash | head -12
```

Output:

```text
switch-shell()
{
  local c n
  c=$(command hop --current bash) || return 0
  n=${c##*/}
  [[ -n $c && $n != bash ]] || return 0
  export HOP_SKIP=1
  [[ $n == pwsh ]] && exec "$c" -NoLogo
  exec "$c"
}
bind -m emacs -x '"\e[15~": switch-shell'
bind -m vi-insert -x '"\e[15~": switch-shell'
```

It defines `switch-shell` and binds it to F5, in both emacs and vi mode. Loading it adds about 35 ms to opening a shell.

## Step 2: Try the keys

Open a new terminal and press **F6**. You see the bindings (the same box `hop keys` prints):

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

Press `q` or Esc to close it. Then:

- **F5** (or type `switch-shell`) opens the shell menu. Press a shell's underlined first letter, or move with the arrow keys and press Enter. Your terminal now runs that shell instead; Esc cancels.
- **F7** opens the guide in a pager: `/` searches, `q` quits.
- **F9 to F12** type and run `mnn`, `fzf`, `lazygit` and `tmux`, as if you had entered them.

The menu lists only shells that are installed, and needs at least two of them.

## Step 3: Make it yours

Create a commented settings file with every option:

```sh
hop --gen-config
```

Output:

```text
OK    hop: wrote ~/.config/easyutils/hop.toml
```

Changes take effect in the next shell you open.

### Bind your own commands

Each `[hop.commands.NAME]` binds a key to a command line. Replace the defaults with your own:

```toml
[hop.commands.htop]
key = "f9"
run = "htop"
about = "Show processes"

[hop.commands.notes]
key = "alt+n"
run = "nvim ~/notes/today.md"
```

As soon as you list one command of your own, the four default commands (F9 to F12) go away; add back the ones you want. The result:

```sh
hop keys
```

Output:

```text
╭─ Keybinds ──────────────────────────╮
│  F5      Switch shell               │
│  F6      List key bindings          │
│  F7      Show the shell guide       │
│  F9      Show processes             │
│  Alt+N   Run nvim ~/notes/today.md  │
╰─────────────────────────────────────╯
```

A key is `f1` to `f12` or `alt+a` to `alt+z`. The defaults avoid every built-in binding of the eight shells; F1 to F4 and F8 are taken by fish and PowerShell. In vi mode, Alt+letter is the same as Esc followed by the letter, so prefer function keys there.

### Tune the startup check

Each shell that loads `hop` checks for the programs you list, and warns about any that are missing. Say what you need, and how to install it:

```toml
[hop.check]
required = ["fzf", "nvim|vim|vi", "lazydocker"]
optional = ["btop"]

[hop.hints]
lazydocker = "brew install lazydocker"
```

`required` entries are shown in red when missing, `optional` ones in yellow. An entry is a command name, a path (`~` is allowed), or alternatives separated by `|`, any one of which is enough. Run the check by hand to see the result:

```sh
hop check bash
```

Output:

```text
[bash] lazydocker is not installed (brew install lazydocker)
[bash] btop is not installed
```

Programs that are found print nothing. To silence the check for one session, set `HOP_QUIET=1`; to turn it off at startup, set `on_start = false` under `[hop.check]`.

### Add your own notes to the guide

Point `hop.guide.file` at a text file, and `hop help` (F7) shows it at the end of the guide. Lines that start with `# ` become headings:

```toml
[hop.guide]
file = "hop-guide.txt"   # next to hop.toml, or an absolute path
```

## Troubleshooting

| Problem | Cause and fix |
| --- | --- |
| A function key does nothing, or something else happens | Your terminal uses that key: F10 often opens the menu bar and F11 toggles full screen. Turn that off in the terminal's settings, or bind the action to another key, for example `menu = "alt+s"` under `[hop.keys]`. |
| Keys work in emacs mode but not in vi mode | Move the `hop init` line after the line that turns on vi mode. |
| Keys work outside tmux but not inside | Check that `default-terminal` in `~/.tmux.conf` is `tmux-256color` or `screen-256color` and known to your system, then reload the shell inside tmux. |
| `the menu needs a terminal` | `hop` was started without a terminal, for example from a script. Use F5 or `switch-shell` in an interactive shell. |
| The menu closes at once with status 1 | Fewer than two of the shells in `hop.menu.shells` are installed. |
| `invalid key 'f13' for 'Switch shell': use f1 to f12 or alt+a to alt+z` | Use a supported key, in lower case. |
| `key f9 is bound twice: Switch shell and Run mnn` | Two bindings use one key. Change one, or set it to `""` to turn it off. |
| `unknown shell: cmd (known: bash fish nushell zsh elvish xonsh pwsh tcsh)` | `hop init` takes one of the listed names. |
| nushell does not see a change in `hop.toml` | `env.nu` rewrites `hop.nu` at the next start. Open a new nushell. |

## Next steps

- [Update, pick tools or uninstall](06-manage-the-install.md): the next guide.
- [hop reference](../03-reference/06-hop.md): every command, setting and environment variable.

---

[← Previous: Rename files to one style with rnm](04-rename-files.md) · [Index](../README.md) · [Next: Update, pick tools or uninstall →](06-manage-the-install.md)
