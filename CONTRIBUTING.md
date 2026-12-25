# Contributing

Everyone taking part in this project follows the [Code of Conduct](CODE_OF_CONDUCT.md).

## Setup

```sh
nix develop          # or install bash 4.4+, shellcheck, shfmt, groff, gnupg, python3, git, bun
bun install          # commitlint and the git hooks
git flow config sync
```

## Build and test

- `run check` (or `bash scripts/check.sh`): `bash -n`, `shellcheck -S style`, `shfmt -d` (settings in `.editorconfig`), the manual pages and every test.
- `run test [FILTER]`: the test files under `tests/`, optionally only those whose path contains FILTER.
- `run test.e2e`: builds signed releases, serves them on 127.0.0.1 and drives `install.sh`.
- `nix flake check`: formatting, the Nix package and the tests in the sandbox.

Tests use the small assertion helpers in `tests/lib/assert.sh`; each `tests/*/test_*.sh` file is a standalone script.

## Repository layout

| Path | Contents |
| --- | --- |
| `bin/` | the four tools |
| `lib/std/` | the shared `std::` library |
| `lib/mnn/`, `lib/rnm/`, `lib/hop/` | tool-only modules |
| `share/man/man1/`, `share/completions/` | manual pages and shell completions |
| `install.sh` | the release installer |
| `scripts/` | `check.sh`, `dist.sh`, `release.sh` |
| `tests/` | unit, integration and end-to-end tests |

## Releasing

Versions follow ZeroVer: the major number is always 0, so there is never a `1.0.0`. Each cycle goes `0.y.z-alpha.N` → `-beta.N` → `-rc.N` → `0.y.z`, and each release moves exactly one step. A release tag must fall on a later calendar day (Asia/Jakarta) than the previous one, unless it is a hotfix: the tag message starts with `hotfix:` and the commit comes from a `hotfix/*` branch.

1. On a `release/X.Y.Z` branch, bump `EASYUTILS_VERSION` in `lib/std/version.sh` and the `.TH` lines of the manual pages, and move the `## [Unreleased]` entries of `CHANGELOG.md` under `## [X.Y.Z] - YYYY-MM-DD`, dated the day you tag. Merge it into `main` and push the signed tag: `git tag -s vX.Y.Z -m "chore(release): X.Y.Z"`.
2. The `release-gate` job checks the tag against these rules and the signature against `KEYS`. `run release.test` runs the gate's tests locally. CircleCI then builds the archive and checksum files and creates a draft GitHub release whose notes are that changelog section.
3. `run release vX.Y.Z` rebuilds the archive locally, checks it matches CI, signs the checksum files with the release key (pinentry asks for the passphrase), uploads the signatures and publishes the release.
4. Approve the `hold-publish` job in CircleCI; it verifies the signatures and uploads `install.sh` and `latest` to `sh.fkp.my.id`. `latest` follows every release until the first final `0.y.z`, and after that only final releases.

## Submitting changes

Branch from `develop` (`git flow feature start <name>`), keep `run check` green, sign off every commit (`git commit -s`) with a Conventional Commits message, and open a pull request against `develop`.

## Reporting security issues

See [SECURITY.md](SECURITY.md).
