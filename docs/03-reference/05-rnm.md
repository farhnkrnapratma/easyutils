# rnm

`rnm` renames the files and folders inside a folder to one case style, and can undo any run from its journal. This page lists every option, style, setting and error. For a walkthrough, see [Rename files to one style with rnm](../02-guides/04-rename-files.md).

## Synopsis

```text
rnm [OPTIONS] DIRECTORY
rnm --rollback [ID|last] [-n] [--force]
rnm --history
```

## Options

| Option | Argument | Default | Description | Example |
| --- | --- | --- | --- | --- |
| `-n`, `--dry-run` | none | off | Print the plan (or the rollback plan) and change nothing. No journal or lock is created. | `rnm -n ~/Downloads` |
| `--kebab-case` | none | default | `my-photo-2024.jpg` | `rnm --kebab-case ~/x` |
| `--snake-case` | none | | `my_photo_2024.jpg` | `rnm --snake-case ~/x` |
| `--camel-case` | none | | `myPhoto2024.jpg` | `rnm --camel-case ~/x` |
| `--pascal-case` | none | | `MyPhoto2024.jpg` | `rnm --pascal-case ~/x` |
| `--screaming-snake-case` | none | | `MY_PHOTO_2024.jpg` | `rnm --screaming-snake-case ~/x` |
| `--rollback [ID]` | journal ID or `last` | `last` | Restore the names of a recorded run. | `rnm --rollback 20261224-223133-1975502` |
| `--force` | none | off | With `--rollback`, restore even when the file at the new name is not the one `rnm` renamed. | `rnm --rollback --force` |
| `--history` | none | | List recorded runs. | `rnm --history` |
| `--config FILE` | path | `~/.config/easyutils/rnm.toml` | Read settings from `FILE`. | `rnm --config ./rnm.toml -n .` |
| `--color WHEN` | `auto`, `always`, `never` | `auto` | Colour messages. | `rnm --color never -n .` |
| `--no-color` | none | off | Same as `--color never`. | |
| `--no-log` | none | off | Do not write a log. Alias: `--disable-log`. The journal is still written, because rollback needs it. | `rnm --no-log ~/x` |
| `-c`, `--gen-config` | none | | Write a commented `rnm.toml`. Never overwrites. | `rnm -c` |
| `--self-update`, `--self-uninstall`, `--self-purge` | none | | See [shared options](01-common.md#options-every-tool-accepts). | |
| `-V`, `--version` | none | | Print the version. | `rnm -V` |
| `-h`, `--help` | none | | Print the help. | `rnm -h` |

## How names are built

- Names are split into words at spaces, punctuation, control characters and changes of case, then joined in the chosen style.
- Letters outside ASCII (`é`, `Ü`, `日本`) are kept as they are, so a name comes out the same in every locale.
- The extension is always lower-cased.
- Names that would become empty (for example `()`) are skipped.
- When two names would become the same, the later one gets a number before the extension: `a-b.txt`, then `a-b-1.txt`. Nothing is overwritten.

```sh
rnm -n ~/styles
```

Output (`~/styles` holds `A B.txt` and `a_b.txt`):

```text
INFO  rnm: scanning ~/styles
[rename] ~/styles/a_b.txt -> ~/styles/a-b.txt
[rename] ~/styles/A B.txt -> ~/styles/a-b-1.txt
INFO  rnm: dry run: 2 rename(s) planned, nothing changed
```

## What is renamed

- Everything under `DIRECTORY`, deepest entries first. `DIRECTORY` itself keeps its name.
- Not names that match `rnm.filter.exclude` (by default: names starting with a dot, `LICENSE*`, `README*`), nor anything inside an excluded folder, unless they match `rnm.filter.include`.
- Symbolic links are renamed; what they point to is not changed.

## Rollback

- Rollback moves an entry back only when the file at the new name is **the same file** that was renamed: same device and inode. Otherwise it reports a conflict and leaves it, unless `--force`.
- It works after Ctrl+C, a crash or `kill -9`, because the journal records each step before and after it runs.
- Running it again is safe; restored entries are counted as `already original`.
- On case-insensitive filesystems (macOS, Windows), a case-only rename such as `File.txt` to `file.txt` is not rolled back: both names find the same file, so rollback reports `conflict (conflict-both)`. Rename it back by hand.

## History

```sh
rnm --history
```

Output:

```text
20261224-223133-1975502  ~/tree     4 step(s)  E 0
```

| Column | Meaning |
| --- | --- |
| `20261224-223133-1975502` | Journal ID: date, time and process ID of the run. Pass it to `--rollback`. |
| `~/tree` | The folder that was renamed. |
| `4 step(s)` | Planned renames. |
| `E 0` | Finished with exit status 0. `incomplete` means the run was interrupted; it can still be rolled back. |

## Settings

`~/.config/easyutils/rnm.toml`. `rnm --gen-config` writes:

```toml
schema = 1

[core]
log = true
log_retention = 14
on_error = "continue"

[rnm]
case = "kebab"

[rnm.filter]
exclude = [".*", "LICENSE*", "README*"]
include = []

[rnm.history]
keep = 20
```

| Key | Type | Default | Description | Example |
| --- | --- | --- | --- | --- |
| `core.log` | boolean | `true` | Write a daily log. | `log = false` |
| `core.log_retention` | integer (days) | `14` | Delete older logs. | `log_retention = 30` |
| `core.color` | string | `"auto"` | `auto`, `always`, `never`. | `color = "never"` |
| `core.on_error` | string | `"continue"` | `stop` ends the run at the first failed rename; the journal still allows a rollback. | `on_error = "stop"` |
| `rnm.case` | string | `"kebab"` | Default style: `kebab`, `snake`, `camel`, `pascal`, `screaming_snake`; the `-case` spellings (`"snake-case"`) work too. | `case = "snake"` |
| `rnm.filter.exclude` | list of globs | `[".*", "LICENSE*", "README*"]` | Names to leave alone. Matched against each part of the path. | `exclude = [".*", "node_modules"]` |
| `rnm.filter.include` | list of globs | `[]` | Names to rename even when they match `exclude`. | `include = [".My Notes"]` |
| `rnm.history.keep` | integer | `20` | Journals to keep, and so how many runs you can undo. Older ones are deleted after a successful run. | `keep = 100` |

Patterns use shell globs: `*`, `?`, `[abc]`. `RNM_CFG_<KEY>` environment variables override the file, and work without one, for example `RNM_CFG_RNM_CASE=snake`.

## Exit status

| Code | When |
| --- | --- |
| 0 | Renamed or restored everything, or there was nothing to do. |
| 1 | A rename failed, a rollback found a conflict, or the folder or journal was not found. |
| 2 | Usage error, for example no folder given. |
| 78 | Invalid or unsafe configuration. |
| 130, 143 | Stopped by SIGINT or SIGTERM; the journal records how far it got. |

## Errors

| Error | Exit | Fix |
| --- | --- | --- |
| `a directory is required` | 2 | Give the folder to rename. |
| `not a directory: PATH` | 1 | Check the path. |
| `identity changed, not restoring: PATH` | 1 | The file at the new name was replaced. Check it; `--force` restores it anyway. |
| `conflict (conflict-identity): PATH` | 1 | Same situation, reported for the original name. |
| `no recorded run matches: ID` | 1 | List the runs with `rnm --history`. |
| `another rnm process holds the lock: FILE` | 1 | Another run or rollback is active. |
| `invalid FILE: FILE: rnm.case: rnm.case: must be one of: …` | 78 | Use one of the listed styles. |
| `config already exists, not overwriting: FILE` | 1 | `--gen-config` never overwrites. |

## Files

| Path | Contents |
| --- | --- |
| `~/.config/easyutils/rnm.toml` | Configuration |
| `~/.local/state/easyutils/rnm/journal/` | One journal per run |
| `~/.local/state/easyutils/rnm/rnm-YYYYMMDD.log` | Daily log |
| `~/.local/state/easyutils/rnm/*.lock` | Lock that stops two runs at once |

## See also

- `man rnm`
- [Rename files to one style with rnm](../02-guides/04-rename-files.md)
- [Safety: rnm journals and rollback](../04-explanation/03-safety.md#rnm-journals-and-rollback)

---

[← Previous: mnn](04-mnn.md) · [Index](../README.md) · [Next: hop →](06-hop.md)
