# rnm: rename files to one case style, and undo it

`rnm` renames everything inside a folder to one naming style: `My Report (Final).docx` becomes `my-report-final.docx`. It shows the full plan first, writes a journal before it touches anything, and can put every name back with `rnm --rollback`, even after a crash halfway through.

**Use it when** a download, photo or project folder is full of spaces, capitals and brackets, and you want names that are easy to type, sort and use in scripts. It is safe to try: preview with `-n`, and undo with `--rollback`.

## Quick start

Preview the plan; nothing changes:

```console
$ rnm -n ~/tree
INFO  rnm: scanning ~/tree
[rename] ~/tree/Holiday Photos/IMG 0001.JPG -> ~/tree/Holiday Photos/img-0001.jpg
[rename] ~/tree/notes_2024.TXT -> ~/tree/notes-2024.txt
[rename] ~/tree/My Report (Final).docx -> ~/tree/my-report-final.docx
[rename] ~/tree/Holiday Photos -> ~/tree/holiday-photos
INFO  rnm: dry run: 4 rename(s) planned, nothing changed
```

`README.md` is not in the plan: README and LICENSE files are left alone by default.

Apply it:

```console
$ rnm ~/tree
...
INFO  rnm: journal 20261224-021623-848099: 4 renamed, 0 failed
```

Changed your mind? Undo the last run:

```console
$ rnm --rollback
INFO  rnm: rollback: 4 restored, 0 already original, 0 conflict(s)
```

## How it works

1. **Scan.** `rnm` walks everything under the folder you give it. The folder itself keeps its name.
2. **Plan.** It computes every new name first. The plan `-n` prints is exactly the one the real run uses.
3. **Journal.** Before the first rename it writes the whole plan to a journal in `~/.local/state/easyutils/rnm/journal/`, and it records each step before and after it runs.
4. **Rename, deepest first.** Files inside a folder are renamed before the folder, so every path in the plan is still valid when its turn comes.

### What is left alone

- **Hidden entries**, names that start with a dot (`.git`, `.env`). Anything inside a hidden folder is skipped too.
- **`README*` and `LICENSE*`** files, by default.
- **Symbolic links** are renamed, but what they point to is not changed.
- Names that would end up empty (for example `()`) are skipped.

### Name clashes

When two names would become the same, the second gets a number before the extension: `a-b.txt`, then `a-b-1.txt`. Nothing is overwritten.

## Case styles

Names are split into words at spaces, punctuation, control characters and changes of case. Letters outside ASCII (`é`, `Ü`, `日本`) are kept as they are, so a name comes out the same in every locale. The extension is always lower-cased.

| Option | Style | `My Photo (2024).JPG` becomes |
| --- | --- | --- |
| `--kebab-case` (default) | kebab | `my-photo-2024.jpg` |
| `--snake-case` | snake | `my_photo_2024.jpg` |
| `--camel-case` | camel | `myPhoto2024.jpg` |
| `--pascal-case` | pascal | `MyPhoto2024.jpg` |
| `--screaming-snake-case` | screaming snake | `MY_PHOTO_2024.jpg` |

To change the default for every run, set `rnm.case` in the configuration.

## Rollback

```sh
rnm --rollback              # undo the most recent run (same as --rollback last)
rnm --rollback -n           # show what would be restored
rnm --history               # list runs: journal ID, folder, steps, result
rnm --rollback 20261224-021623-848099   # undo a given run
```

Rollback is careful. It moves an entry back only when the file at the new name is **the same file** that was renamed: same device, same inode. So:

- It works after Ctrl+C, a crash, or even `kill -9` in the middle of a run, because the journal records how far the run got.
- It never overwrites a file it doesn't recognise. If you created a new `notes-2024.txt` after the run, rollback reports a conflict and leaves it.
- It can be run again safely: on a folder that is already restored it reports `already original`.

If you have checked a conflicting file and still want it moved back, add `--force`.

`--history` shows each run:

```console
$ rnm --history
20261224-021623-848099  tree                       4 step(s)  E 0
```

The last column is `E` and the exit status for a run that finished (`E 0` is success), or `incomplete` for a run that was interrupted. An incomplete run can still be rolled back.

## Options

| Option | What it does |
| --- | --- |
| `-n`, `--dry-run` | Print the plan and change nothing. No journal or lock is created. |
| `--kebab-case`, `--snake-case`, `--camel-case`, `--pascal-case`, `--screaming-snake-case` | Pick the style for this run. |
| `--rollback [ID\|last]` | Restore a run. The default is the most recent. |
| `--force` | With `--rollback`, restore even when the file at the new name is a different file. |
| `--history` | List recorded runs. |
| `--config FILE` | Read settings from `FILE`. |
| `--color WHEN`, `--no-color` | `auto`, `always` or `never`. |
| `--no-log`, `--disable-log` | Do not write a log. The journal is still written, because rollback needs it. |
| `-c`, `--gen-config` | Write `~/.config/easyutils/rnm.toml` with the defaults. |
| `--self-update`, `--self-uninstall`, `--self-purge` | See [Updating](01-install.md#updating). |
| `-V`, `-h` | Version, help. |

## Configuration

`~/.config/easyutils/rnm.toml`. Write a commented one with `rnm --gen-config`:

```toml
schema = 1

[core]
log = true
log_retention = 14        # days of logs to keep

[rnm]
case = "kebab"            # kebab, snake, camel, pascal or screaming_snake

[rnm.filter]
exclude = [".*", "LICENSE*", "README*"]
include = []

[rnm.history]
keep = 20                 # journals to keep; older ones go after a successful run
```

| Key | Default | Meaning |
| --- | --- | --- |
| `rnm.case` | `"kebab"` | Default style. The `-case` spellings (`"snake-case"`) work too. |
| `rnm.filter.exclude` | `[".*", "LICENSE*", "README*"]` | Names to leave alone. |
| `rnm.filter.include` | `[]` | Names to rename even when they match `exclude`. |
| `rnm.history.keep` | `20` | How many journals, and so how many runs you can undo, are kept. |

Filters are shell glob patterns (`*`, `?`, `[abc]`) matched against **each part of the path**. An excluded folder therefore hides everything inside it. `include` wins over `exclude`.

`RNM_CFG_<KEY>` environment variables override the file for one run, for example `RNM_CFG_RNM_CASE=snake rnm ~/notes`.

## Recipes

**Tidy the Downloads folder with snake_case.**

```sh
rnm -n --snake-case ~/Downloads   # look first
rnm --snake-case ~/Downloads
```

**Leave a folder alone.** Add its name to `exclude`, for example `exclude = [".*", "LICENSE*", "README*", "node_modules", "*.git"]`.

**Rename dotfiles too.** Remove `".*"` from `exclude`, or add one name to `include`, for example `include = [".My Notes"]`.

**Keep only project docs untouched.** Add patterns like `"CHANGELOG*"` and `"CONTRIBUTING*"` to `exclude`.

**Undo something from last week.** Find it with `rnm --history`, then `rnm --rollback <ID>`. Make sure `rnm.history.keep` is large enough to keep it.

## Troubleshooting

| Message | Cause and fix |
| --- | --- |
| `conflict (...)` during rollback | The file at the new name is not the one `rnm` renamed (you replaced or recreated it), or the original name is taken. Check the file, then use `--force` if you are sure. |
| `another rnm process holds the lock` | Another run or rollback is active. Wait for it to finish. |
| Nothing is renamed | Every name is already in the style, or excluded. Check `rnm.filter` with `rnm -n`. |
| A case-only rename (`File.txt` to `file.txt`) is not rolled back on macOS or Windows | On case-insensitive filesystems a case-only rename is found by inode, but it is rolled back only when both names show up in the same folder listing. |

Rollback uses `stat` (GNU or BSD) to compare file identities.

See also `man rnm`.
