# Install, update and uninstall

## Requirements

- **bash 4.4 or newer** to run the tools. Linux and the BSDs ship it. macOS ships bash 3.2, so install a newer one first with `brew install bash` or MacPorts. The tools find `/opt/homebrew/bin/bash`, `/opt/local/bin/bash` and `/usr/local/bin/bash` themselves, so your login shell can stay as it is.
- `curl` and the usual coreutils (`tar`, `sha512sum` or `shasum`) for the installer.
- `gpg` (optional but recommended) to verify the release signature.

Each tool also uses programs it works with: `mnn` needs the package managers it updates, and `hop` the shells it offers. None of them is required to install.

## Quick install

```sh
curl -fsSL https://sh.fkp.my.id/easyutils/install.sh | bash
```

What happens:

1. The installer downloads the latest release and its checksum files.
2. It checks the strongest checksum available: SHA-512, then BLAKE2, then SHA-256. MD5 is published for old tools but is never trusted.
3. If `gpg` is installed, it checks the signature on the checksum file against the pinned release key `440D2C6DF110AF257A97C26507723A92A04788B3` (see [`KEYS`](../KEYS)). Without `gpg` it says `checking checksums only` and goes on. Add `--verify-signature` to refuse to install without it.
4. It unpacks the release into `~/.local/share/easyutils/versions/<version>/`. It then links the tools into `~/.local/bin`, the manual pages into `~/.local/share/man/man1`, and the completions into the bash, zsh and fish completion directories.
5. It runs the new version once as a self-test. If that fails, it switches back to the version you had.

If `~/.local/bin` is not on your `PATH`, the installer prints the line to add to your shell's startup file, for example:

```sh
export PATH="$HOME/.local/bin:$PATH"
```

## Installer options

When you pipe the installer into bash, pass options after `bash -s --`:

```sh
curl -fsSL https://sh.fkp.my.id/easyutils/install.sh | bash -s -- --only run,rnm
```

| Command | What it does |
| --- | --- |
| `install` | Install a release. This is the default. |
| `update` | Install the latest release if it is newer than the installed one. |
| `uninstall` | Remove easyutils, and keep your configuration and logs. |
| `purge` | Remove easyutils, the `mnn` schedules, and all configuration, logs, state and caches. It asks first. |
| `version` | Print the installed version and tools. |

| Option | What it does |
| --- | --- |
| `--version VERSION` | Install a given release, for example `--version v1.0.0`, instead of the latest. |
| `--only TOOL[,TOOL]` | Install only these tools: `run`, `mnn`, `rnm`, `hop`. |
| `--exclude TOOL[,TOOL]` | Install every tool except these. |
| `--prefix DIR` | Install under `DIR` instead of `~/.local`. It must be an absolute path. |
| `--system` | Install under `/usr/local`, for every user. Run it as root. |
| `--from-file TARBALL` | Install a release tarball you downloaded. Its checksum files must sit next to it. |
| `--from-dir DIR` | Install from an unpacked release or a git checkout, without verification. |
| `--verify-signature` | Fail if `gpg` is missing instead of checking checksums only. |
| `--force` | Reinstall the same version. Also move files that are in the way of a link into `share/easyutils/backup/`. |
| `-n`, `--dry-run` | Print what would change, and change nothing. |
| `-y`, `--yes` | Do not ask before `purge`. |
| `-q`, `--quiet` | Print only errors. |

### Examples

```sh
# Only run and rnm
curl -fsSL https://sh.fkp.my.id/easyutils/install.sh | bash -s -- --only run,rnm

# Everything except mnn
curl -fsSL https://sh.fkp.my.id/easyutils/install.sh | bash -s -- --exclude mnn

# A specific release
curl -fsSL https://sh.fkp.my.id/easyutils/install.sh | bash -s -- --version v1.0.0

# For all users, into /usr/local
curl -fsSL https://sh.fkp.my.id/easyutils/install.sh -o install.sh
sudo bash install.sh --system

# See what an install would do
bash install.sh --dry-run
```

The tool selection is remembered in `~/.local/share/easyutils/TOOLS`. A later `update`, or a plain reinstall, installs the same tools. To change it, pass `--only` or `--exclude` again.

## Read before you run

If you would rather not pipe a script into bash:

1. Download `install.sh`, `easyutils-<version>.tar.gz`, `SHA512SUMS` and `SHA512SUMS.asc` from the [releases page](https://github.com/farhnkrnapratma/easyutils/releases) into one directory.
2. Import the key from [`KEYS`](../KEYS) (`gpg --import KEYS`), then check the signature and the checksums:

   ```sh
   gpg --verify SHA512SUMS.asc SHA512SUMS
   sha512sum -c --ignore-missing SHA512SUMS
   ```

3. Read `install.sh`, then run `bash install.sh --from-file easyutils-<version>.tar.gz`.

## Updating

Any tool can update the whole suite:

```sh
run --self-update        # or mnn --self-update, rnm --self-update, hop --self-update
```

This runs the installed `install.sh update`. It does nothing if you already have the latest release. Updating keeps your tool selection, your configuration and your logs. Two versions are kept on disk, so a failed self-test rolls back by itself.

`--self-update`, `--self-uninstall` and `--self-purge` are refused when a tool runs from a git checkout or from the Nix store, because the installer does not manage those copies. Update them with `git pull` or Nix instead.

## Uninstalling

```sh
run --self-uninstall     # remove the tools; keep ~/.config/easyutils and logs
run --self-purge         # also remove schedules, configuration, logs, state and caches
```

These are the same as `install.sh uninstall` and `install.sh purge`. `purge` runs `mnn schedule remove` first, so no timer or cron entry is left behind. It then deletes:

- `~/.config/easyutils/`
- `~/.local/state/easyutils/`
- `~/.cache/easyutils/`

Remove the `hop init` line from your shell startup files yourself.

The installer removes only the links it created (listed in `~/.local/share/easyutils/MANIFEST`). A file of your own with the same name is left alone.

## Nix

```sh
# Try a tool without installing it
nix run github:farhnkrnapratma/easyutils#run -- --list

# Install all tools into your profile
nix profile install github:farhnkrnapratma/easyutils

# Install one tool
nix profile install github:farhnkrnapratma/easyutils#rnm
```

The flake has `packages.default` with all tools and one package per tool (`run`, `mnn`, `rnm`, `hop`). In a NixOS or home-manager configuration, pick tools with an override:

```nix
environment.systemPackages = [
  (inputs.easyutils.packages.${pkgs.system}.default.override { tools = [ "run" "hop" ]; })
];
```

`nix develop` opens a shell with every shell `hop` supports and the tools from `bin/` on `PATH`, for trying changes.

## Shell completions

The installer links completions for:

- **bash**: `~/.local/share/bash-completion/completions/`. bash-completion loads these automatically.
- **zsh**: `~/.local/share/zsh/site-functions/`. If completions do not appear, add this before `compinit` in `~/.zshrc`:

  ```zsh
  fpath=(~/.local/share/zsh/site-functions $fpath)
  ```

- **fish**: `~/.local/share/fish/vendor_completions.d/`. fish loads these automatically.
- **nushell**: nushell has no completion directory, so source the file you want in `config.nu`:

  ```nu
  source ~/.local/share/easyutils/current/share/completions/nu/run.nu
  ```

`run`'s completions read target names from the nearest `run.toml`, so they always match the project you are in.

## What gets installed where

| Path (default prefix `~/.local`) | Contents |
| --- | --- |
| `bin/run`, `bin/mnn`, `bin/rnm`, `bin/hop` | Links to the current version |
| `share/easyutils/versions/<version>/` | The installed releases. The current one and the previous one are kept. |
| `share/easyutils/current` | A link to the active version |
| `share/easyutils/TOOLS`, `MANIFEST` | The selected tools and the links the installer made |
| `share/man/man1/*.1` | Manual pages |
| `~/.config/easyutils/<tool>.toml` | Your configuration (created by you, or by `<tool> --gen-config`) |
| `~/.local/state/easyutils/<tool>/` | Logs, journals, locks, trust records and the config cache |
