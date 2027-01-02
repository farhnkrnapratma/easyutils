# Update, pick tools or uninstall

This guide covers everything you do with the installer after the first install: update, install only some tools, install a given version, install for every user, install without piping a script into bash, use Nix, set up shell completions, and remove easyutils. Each section stands on its own; jump to the one you need.

## Before you start

- You have installed easyutils once, as in [Install easyutils](../01-getting-started/01-install.md), or you are about to.
- When you pipe the installer into bash, options go after `bash -s --`:

  ```sh
  curl -fsSL https://sh.fkp.my.id/easyutils/install.sh | bash -s -- --only run,rnm
  ```

  With a downloaded copy you pass them directly: `bash install.sh --only run,rnm`.

## Update

Any tool can update the whole suite:

```sh
run --self-update
```

Output, when you already have the latest release:

```text
easyutils: easyutils 0.1.0-alpha.20270104.1 is already the latest
```

`mnn --self-update`, `rnm --self-update` and `hop --self-update` do the same thing: they run the installed `install.sh update`. When a newer release exists, it is downloaded, verified and installed like the first time. Your tool selection, configuration and logs are kept. The previous version stays on disk, and if the new one fails its self-test, the installer switches back to it.

Copies that the installer did not install are refused, because it cannot manage them: a git checkout (update it with `git pull`) or the Nix store (update it with Nix).

## Install only some tools

Pick the tools with `--only`, or leave some out with `--exclude`:

```sh
curl -fsSL https://sh.fkp.my.id/easyutils/install.sh | bash -s -- --only run,rnm
```

Output:

```text
easyutils: downloading easyutils 0.1.0-alpha.20270104.1
easyutils: signature ok (SHA512SUMS, key 440D2C6DF110AF257A97C26507723A92A04788B3)
easyutils: checksum ok (SHA512SUMS)
easyutils: installed easyutils 0.1.0-alpha.20270104.1 (run rnm) under ~/.local
easyutils: zsh: add ~/.local/share/zsh/site-functions to fpath if completions are missing
easyutils: nushell: source ~/.local/share/easyutils/current/share/completions/nu/<tool>.nu in your config
```

The selection is remembered in `~/.local/share/easyutils/TOOLS`, so later updates install the same tools. To change it, run the installer again with a new `--only` or `--exclude`; add `--force` when the version is the same as the installed one:

```sh
curl -fsSL https://sh.fkp.my.id/easyutils/install.sh | bash -s -- --exclude mnn --force
```

The last lines of the output show the new selection:

```text
easyutils: installed easyutils 0.1.0-alpha.20270104.1 (run rnm hop) under ~/.local
```

Check what is installed at any time:

```sh
bash ~/.local/share/easyutils/current/install.sh version
```

Output:

```text
0.1.0-alpha.20270104.1 (run mnn rnm hop)
```

## Preview what the installer would do

`-n` prints every change and makes none:

```sh
bash install.sh -n --only run,rnm --force
```

Output (shortened):

```text
easyutils: downloading easyutils 0.1.0-alpha.20270104.1
easyutils: signature ok (SHA512SUMS, key 440D2C6DF110AF257A97C26507723A92A04788B3)
easyutils: checksum ok (SHA512SUMS)
[dry-run] mkdir -p -- ~/.local/share/easyutils
[dry-run] mkdir -p -- ~/.local/share/easyutils/versions
...
[dry-run] ln -sfn -- ~/.local/share/easyutils/current/bin/run ~/.local/bin/run
...
[dry-run] ln -sfn -- ~/.local/share/easyutils/current/bin/rnm ~/.local/bin/rnm
...
easyutils: installed easyutils 0.1.0-alpha.20270104.1 (run rnm) under ~/.local
```

## Install a given version

```sh
curl -fsSL https://sh.fkp.my.id/easyutils/install.sh | bash -s -- --version v0.1.0-alpha.20270104.1
```

Release names are on the [releases page](https://github.com/farhnkrnapratma/easyutils/releases). `--version` also lets you go back to an older release than the one installed; a plain `update` never does that.

## Install for every user

Download the installer, read it, then run it as root with `--system`:

```sh
curl -fsSL https://sh.fkp.my.id/easyutils/install.sh -o install.sh
sudo bash install.sh --system
```

This installs under `/usr/local` instead of `~/.local`. The installer refuses folders under `/usr/local` that are symbolic links, not owned by root, or writable by group or others, because every user would run what is in them.

Update or remove it as root too: `sudo run --self-update`, `--self-uninstall` or `--self-purge`. The tools see that the install is a system one because its folder under `/usr/local` is owned by root.

To install somewhere else for yourself, use `--prefix DIR` with an absolute path.

## Install without piping into bash

If you prefer to check everything yourself first:

1. Download `install.sh`, `easyutils-0.1.0-alpha.20270104.1.tar.gz`, `SHA512SUMS` and `SHA512SUMS.asc` from the [releases page](https://github.com/farhnkrnapratma/easyutils/releases) into one folder.
2. Import the release key from [`KEYS`](../../KEYS) and check the signature and the checksum:

   ```sh
   gpg --import KEYS
   gpg --verify SHA512SUMS.asc SHA512SUMS
   sha512sum -c --ignore-missing SHA512SUMS
   ```

3. Read `install.sh`, then install the tarball you checked:

   ```sh
   bash install.sh --from-file easyutils-0.1.0-alpha.20270104.1.tar.gz
   ```

The installer checks the tarball again against the checksum files next to it. Add `--verify-signature` to any install to refuse to go on without `gpg`.

## Use Nix

```sh
# Try a tool without installing it
nix run github:farhnkrnapratma/easyutils#run -- --list

# Install all tools into your profile
nix profile install github:farhnkrnapratma/easyutils

# Install one tool
nix profile install github:farhnkrnapratma/easyutils#rnm
```

The flake has `packages.default` with every tool and one package per tool (`run`, `mnn`, `rnm`, `hop`). In a NixOS or home-manager configuration, choose tools with an override:

```nix
environment.systemPackages = [
  (inputs.easyutils.packages.${pkgs.system}.default.override { tools = [ "run" "hop" ]; })
];
```

Nix installs are updated with Nix; `--self-update` refuses them.

## Set up shell completions

The installer links completions for bash, zsh and fish. bash (with bash-completion) and fish load them by themselves. The others need one line:

- **zsh**: if completions don't appear, add this before `compinit` in `~/.zshrc`:

  ```zsh
  fpath=(~/.local/share/zsh/site-functions $fpath)
  ```

- **nushell**: source the file for each tool in `config.nu`:

  ```nu
  source ~/.local/share/easyutils/current/share/completions/nu/run.nu
  ```

`run`'s completions read target names from the nearest `run.toml`, so they always match the project you are in.

## Uninstall

Remove the tools and keep your settings and logs:

```sh
run --self-uninstall
```

Output:

```text
easyutils: removed easyutils 0.1.0-alpha.20270104.1
```

Remove everything, including `mnn` schedules, configuration, logs, state and caches:

```sh
run --self-purge
```

It asks first:

```text
Remove easyutils with its schedules, configuration and logs? [y/N] y
easyutils: removed easyutils 0.1.0-alpha.20270104.1
easyutils: removed easyutils configuration, state and cache
```

`--self-purge` deletes `~/.config/easyutils/`, `~/.local/state/easyutils/` and `~/.cache/easyutils/`. In a script, where nobody can answer, use the installer with `-y`:

```sh
bash ~/.local/share/easyutils/current/install.sh purge -y
```

Then delete the `hop init` lines from your shell startup files yourself. The installer only removes the links it created (they are listed in `~/.local/share/easyutils/MANIFEST`); a file of your own with the same name is left alone.

## Troubleshooting

| Message | Cause and fix |
| --- | --- |
| `unknown tool: nope (see install.sh --help)` | `--only` and `--exclude` take `run`, `mnn`, `rnm` and `hop`. |
| `easyutils … is already installed` | The same version and tools are installed. Add `--force` to install again, for example to change the tool selection. |
| `… exists and is not from easyutils; move it away or use --force` | A file of yours is where a link should go. Move it, or add `--force` to move it into `~/.local/share/easyutils/backup/`. |
| `--system needs root; run it with sudo` | Run a `--system` install with `sudo`. |
| `refusing to install into a user prefix as root; use --system` | Run a per-user install as your own user. |
| `--self-update` is refused | The tool runs from a git checkout or the Nix store. Update it with `git pull` or Nix. |
| `failed its self-test; kept …` | The new version did not start, and the installer kept the one you had. Report it on the [issue tracker](https://github.com/farhnkrnapratma/easyutils/issues). |

## Next steps

- [install.sh reference](../03-reference/02-install-sh.md): every command and option.
- [Shared options, files and exit codes](../03-reference/01-common.md#files-and-folders): where every file lives.

---

[← Previous: Set up hop in your shells](05-set-up-hop.md) · [Index](../README.md) · [Next: Shared options, files and exit codes →](../03-reference/01-common.md)
