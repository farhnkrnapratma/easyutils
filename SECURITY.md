# Security

## Reporting

Please report vulnerabilities privately through [GitHub security advisories](https://github.com/farhnkrnapratma/easyutils/security/advisories/new) or by email to contact@fkp.my.id. Do not open a public issue. You will get an answer within a week.

## Release integrity

Every release ships `SHA512SUMS`, `B2SUMS` and `SHA256SUMS`, each signed with the OpenPGP key `440D2C6DF110AF257A97C26507723A92A04788B3` (in [`KEYS`](KEYS)), plus `MD5SUMS` for legacy tools only. `install.sh` verifies the strongest checksum it can compute and, when `gpg` is installed, the signature against that key. `--verify-signature` makes `gpg` mandatory.

To verify by hand:

```sh
gpg --import KEYS
gpg --verify SHA512SUMS.asc SHA512SUMS
sha512sum --check --ignore-missing SHA512SUMS
```

## Design notes

- `run` executes the commands in a `run.toml` only after you trust that file; trust is keyed by its path and the hash of its content, so any edit asks again.
- No tool runs as root. `mnn` reaches system package managers through `sudo` or `doas` found in trusted system directories, and scheduled jobs run as your user.
- Configuration files that are symlinks, owned by someone else or writable by group or others are refused.
