# Install

```sh
curl -fsSL https://sh.fkp.my.id/easyutils/install.sh | bash
```

The installer needs bash 4.4+ (on macOS: `brew install bash`), installs into `~/.local` and verifies the release:

- the strongest checksum available (SHA-512, BLAKE2 or SHA-256; MD5 is published but never trusted),
- the GPG signature of the checksum file when `gpg` is installed, against the pinned key `440D2C6DF110AF257A97C26507723A92A04788B3` (see [`KEYS`](../KEYS)). Add `--verify-signature` to refuse installing without `gpg`.

Pass options after `bash -s --`:

```sh
curl -fsSL https://sh.fkp.my.id/easyutils/install.sh | bash -s -- --only run,rnm      # only some tools
curl -fsSL https://sh.fkp.my.id/easyutils/install.sh | bash -s -- --exclude mnn        # all but some
curl -fsSL https://sh.fkp.my.id/easyutils/install.sh | bash -s -- --version v1.0.0     # a given release
sudo bash install.sh --system                                                         # into /usr/local
```

The tool selection is remembered for `update`. Later, `run --self-update` (or any tool's `--self-update`, `--self-uninstall`, `--self-purge`) calls the installed installer. `install.sh uninstall` keeps your configuration; `install.sh purge` also removes schedules, configuration, logs and state.

Prefer to read before you run? Download `install.sh` and `SHA512SUMS.asc` from the [release](https://github.com/farhnkrnapratma/easyutils/releases), check them with `gpg --verify`, then run `bash install.sh`.

## Nix

```sh
nix run github:farhnkrnapratma/easyutils#run -- --list
nix profile install github:farhnkrnapratma/easyutils
```

The flake's `packages.default` installs all tools; override `tools` to pick some, for example `easyutils.override { tools = [ "run" ]; }`.
