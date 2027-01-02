# Install easyutils

This tutorial installs all four tools into your home folder, checks that they work, and makes sure your shell can find them. It takes about five minutes. If you want only some tools, a system-wide install or Nix, finish this page first, then read [Update, pick tools or uninstall](../02-guides/06-manage-the-install.md).

## Before you start

You need:

- **Linux, macOS or a BSD**, and a normal user account. The tools refuse to run as root, and so does a per-user install.
- **bash 4.4 or newer.** Check with `bash --version`. Linux and the BSDs ship a new enough bash. macOS ships bash 3.2, so install a newer one first with `brew install bash` (or MacPorts). You don't need to change your login shell: the tools find `/opt/homebrew/bin/bash`, `/usr/local/bin/bash` and `/opt/local/bin/bash` themselves.
- **curl**, `tar` and a checksum tool (`sha512sum` or `shasum`). They are installed on almost every system.
- **gpg** (optional, recommended). With it, the installer also checks the release signature.

## Step 1: Run the installer

```sh
curl -fsSL https://sh.fkp.my.id/easyutils/install.sh | bash
```

This downloads the installer and runs it with bash. The installer then downloads the latest release, checks it, and installs it under `~/.local`.

Output:

```text
easyutils: downloading easyutils 0.1.0-alpha.20270104.1
easyutils: signature ok (SHA512SUMS, key 440D2C6DF110AF257A97C26507723A92A04788B3)
easyutils: checksum ok (SHA512SUMS)
easyutils: installed easyutils 0.1.0-alpha.20270104.1 (run mnn rnm hop) under ~/.local
easyutils: zsh: add ~/.local/share/zsh/site-functions to fpath if completions are missing
easyutils: nushell: source ~/.local/share/easyutils/current/share/completions/nu/<tool>.nu in your config
```

What each line means:

1. **downloading**: the release archive and its checksum files come from the project's GitHub releases.
2. **signature ok**: the checksum file is signed by the release key `440D2C6DF110AF257A97C26507723A92A04788B3`, which is built into the installer. Without `gpg` you see `easyutils: warning: gpg not found; checking checksums only` instead, and the install goes on.
3. **checksum ok**: the archive matches the signed checksum. A changed or damaged archive stops the install here.
4. **installed**: the tools are in `~/.local/share/easyutils/versions/0.1.0-alpha.20270104.1/`, with links in `~/.local/bin`, manual pages in `~/.local/share/man/man1` and shell completions in the usual folders. The new version was started once as a self-test before the links were made.
5. The last two lines are tips for zsh and nushell completions. You can ignore them for now; [shell completions](../02-guides/06-manage-the-install.md#set-up-shell-completions) covers them.

If you would rather read the installer before you run it, see [Install without piping into bash](../02-guides/06-manage-the-install.md#install-without-piping-into-bash).

## Step 2: Check that the tools run

Open a new terminal, then ask each tool for its version:

```sh
run -V; mnn -V; rnm -V; hop -V
```

Output:

```text
run (easyutils) 0.1.0-alpha.20270104.1
mnn (easyutils) 0.1.0-alpha.20270104.1
rnm (easyutils) 0.1.0-alpha.20270104.1
hop (easyutils) 0.1.0-alpha.20270104.1
```

If you see these four lines, you are done. Go on to [First steps with every tool](02-first-steps.md).

## Step 3 (only if needed): Add `~/.local/bin` to your PATH

If your shell says `run: command not found`, it does not look in `~/.local/bin` yet. The installer tells you so at the end of its output:

```text
easyutils: add /home/you/.local/bin to PATH, for example: export PATH="/home/you/.local/bin:$PATH"
```

Add that line to your shell's startup file, then open a new terminal:

| Shell | File | Line |
| --- | --- | --- |
| bash | `~/.bashrc` | `export PATH="$HOME/.local/bin:$PATH"` |
| zsh | `~/.zshrc` | `export PATH="$HOME/.local/bin:$PATH"` |
| fish | run once | `fish_add_path ~/.local/bin` |

Then repeat step 2.

## Troubleshooting

| Message | What to do |
| --- | --- |
| `easyutils needs bash 4.4 or newer (macOS: brew install bash)` | Install a newer bash, then run the installer again. |
| `refusing to install into a user prefix as root; use --system` | Run the installer as your normal user. For an install for every user, see [Install for every user](../02-guides/06-manage-the-install.md#install-for-every-user). |
| `checksum mismatch` | The download was changed or damaged. Run the installer again. If it happens again, report it as a security problem (see [SECURITY.md](../../SECURITY.md)). |
| `bad signature` | The checksum file was not signed by the release key. Do not install; report it as a security problem. |
| `… exists and is not from easyutils; move it away or use --force` | A file of yours, for example an older `run` script, is in `~/.local/bin`. Move it away, or run the installer with `--force` (pass it as `bash -s -- --force`), which moves it into `~/.local/share/easyutils/backup/`. |
| `failed its self-test; kept …` | The new version did not start, so the installer kept the version you had. Report it on the [issue tracker](https://github.com/farhnkrnapratma/easyutils/issues) with the installer output. |

## Next steps

- [First steps with every tool](02-first-steps.md): try `run`, `rnm`, `mnn` and `hop` once each.
- [Update, pick tools or uninstall](../02-guides/06-manage-the-install.md): everything else the installer can do.

---

[Index](../README.md) · [Next: First steps with every tool →](02-first-steps.md)
