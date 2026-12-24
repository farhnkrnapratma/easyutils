# Rename files to one style with rnm

This guide shows you how to rename everything in a folder to one naming style with `rnm`, safely: preview the plan, apply it, check it, and undo it if you change your mind. Use it when a downloads, photos or project folder is full of spaces, capitals and brackets, and you want names that are easy to type, sort and use in scripts.

## Before you start

- `rnm` is installed (`rnm -V` works). See [Install easyutils](../01-getting-started/01-install.md).
- You know which folder to tidy. The examples use `~/tree`, which contains:

  ```text
  ~/tree/Holiday Photos/IMG 0001.JPG
  ~/tree/My Report (Final).docx
  ~/tree/notes_2024.TXT
  ~/tree/README.md
  ~/tree/.hidden file
  ```

## Step 1: Preview the plan

Always look first. `-n` prints the plan and changes nothing:

```sh
rnm -n ~/tree
```

Output:

```text
INFO  rnm: scanning ~/tree
[rename] ~/tree/Holiday Photos/IMG 0001.JPG -> ~/tree/Holiday Photos/img-0001.jpg
[rename] ~/tree/My Report (Final).docx -> ~/tree/my-report-final.docx
[rename] ~/tree/notes_2024.TXT -> ~/tree/notes-2024.txt
[rename] ~/tree/Holiday Photos -> ~/tree/holiday-photos
INFO  rnm: dry run: 4 rename(s) planned, nothing changed
```

Read it like this:

- Each `[rename]` line is one rename, old name first.
- **The folder itself keeps its name.** Only what is inside `~/tree` is renamed.
- **Deepest first.** `IMG 0001.JPG` is renamed before its folder, so its path is still valid when its turn comes.
- **Left alone:** `README.md` (README and LICENSE files are excluded by default) and `.hidden file` (names starting with a dot, and everything inside such folders).
- The extension is always lower-cased: `.JPG` becomes `.jpg`.

The plan goes to standard output and the messages to standard error, so you can save just the plan:

```sh
rnm -n ~/tree > plan.txt
```

## Step 2: Pick a style

The default style is `kebab-case`. Choose another for one run with an option. Here is what each does to `My Photo (2024).JPG`:

| Option | Result |
| --- | --- |
| `--kebab-case` (default) | `my-photo-2024.jpg` |
| `--snake-case` | `my_photo_2024.jpg` |
| `--camel-case` | `myPhoto2024.jpg` |
| `--pascal-case` | `MyPhoto2024.jpg` |
| `--screaming-snake-case` | `MY_PHOTO_2024.jpg` |

For example:

```sh
rnm -n --snake-case ~/styles
```

Output:

```text
INFO  rnm: scanning ~/styles
[rename] ~/styles/My Photo (2024).JPG -> ~/styles/my_photo_2024.jpg
INFO  rnm: dry run: 1 rename(s) planned, nothing changed
```

Names are split into words at spaces, punctuation and changes of case. Letters outside ASCII (`é`, `Ü`, `日本`) are kept as they are.

## Step 3: Apply it

Run the same command without `-n`:

```sh
rnm ~/tree
```

Output:

```text
INFO  rnm: scanning ~/tree
[rename] ~/tree/Holiday Photos/IMG 0001.JPG -> ~/tree/Holiday Photos/img-0001.jpg
[rename] ~/tree/My Report (Final).docx -> ~/tree/my-report-final.docx
[rename] ~/tree/notes_2024.TXT -> ~/tree/notes-2024.txt
[rename] ~/tree/Holiday Photos -> ~/tree/holiday-photos
INFO  rnm: journal 20261224-223133-1975502: 4 renamed, 0 failed
```

The last line names the **journal**: before the first rename, `rnm` writes the whole plan to a journal, and it records each step as it goes. That is what makes undo possible, even after a crash.

Check the result:

```sh
ls -A ~/tree ~/tree/holiday-photos
```

Output:

```text
~/tree:
.hidden file
README.md
holiday-photos
my-report-final.docx
notes-2024.txt

~/tree/holiday-photos:
img-0001.jpg
```

## Step 4: Undo it

Preview the undo, then do it:

```sh
rnm --rollback -n
```

Output:

```text
INFO  rnm: rolling back 20261224-223133-1975502 in ~/tree
[restore] ~/tree/holiday-photos -> ~/tree/Holiday Photos
[restore] ~/tree/notes-2024.txt -> ~/tree/notes_2024.TXT
[restore] ~/tree/my-report-final.docx -> ~/tree/My Report (Final).docx
[restore] ~/tree/Holiday Photos/img-0001.jpg -> ~/tree/Holiday Photos/IMG 0001.JPG
INFO  rnm: dry run: 4 would be restored, 0 already original, 0 conflict(s)
```

```sh
rnm --rollback
```

Output:

```text
INFO  rnm: rolling back 20261224-223133-1975502 in ~/tree
INFO  rnm: rollback: 4 restored, 0 already original, 0 conflict(s)
```

Running it again is harmless; it finds nothing to do:

```text
INFO  rnm: rollback: 0 restored, 4 already original, 0 conflict(s)
```

`--rollback` undoes the most recent run. To undo an older one, find its journal ID with `--history`:

```sh
rnm --history
```

Output:

```text
20261224-223133-1975502  ~/tree     4 step(s)  E 0
```

The columns are the journal ID, the folder, the number of steps, and the result: `E 0` means the run finished with exit status 0, and `incomplete` means it was interrupted (it can still be rolled back). Then:

```sh
rnm --rollback 20261224-223133-1975502
```

`rnm` keeps the 20 most recent journals. Raise `rnm.history.keep` in the configuration to be able to undo older runs.

## When rollback finds a conflict

Rollback moves a file back only if it is **the same file** `rnm` renamed (same device and inode). If you replaced a renamed file with a new one, rollback leaves it alone and says so:

```text
INFO  rnm: rolling back 20261224-223140-1976432 in ~/tree
ERROR rnm: identity changed, not restoring: ~/tree/notes-2024.txt
ERROR rnm: conflict (conflict-identity): ~/tree/notes_2024.TXT
INFO  rnm: rollback: 3 restored, 0 already original, 1 conflict(s)
```

The three other names were restored, and `rnm` exited with 1. Look at the file. If you do want it moved back anyway, add `--force`:

```sh
rnm --rollback --force
```

Output:

```text
INFO  rnm: rolling back 20261224-223140-1976432 in ~/tree
INFO  rnm: rollback: 1 restored, 3 already original, 0 conflict(s)
```

## Change what is renamed

The defaults live in `~/.config/easyutils/rnm.toml`. Create a commented copy with `rnm --gen-config`, then edit it:

```toml
[rnm]
case = "snake"

[rnm.filter]
exclude = [".*", "LICENSE*", "README*", "node_modules"]
include = []
```

- `case` sets the default style.
- `exclude` lists names to leave alone, as shell patterns (`*`, `?`, `[abc]`). A pattern is matched against each part of the path, so excluding a folder name also skips everything inside it.
- `include` lists names to rename even when they match `exclude`; for example `include = [".My Notes"]` renames that one dot-folder.

To change the style for one run without editing the file, set `RNM_CFG_RNM_CASE`:

```sh
RNM_CFG_RNM_CASE=snake rnm -n ~/styles
```

Output:

```text
INFO  rnm: scanning ~/styles
[rename] ~/styles/My Photo (2024).JPG -> ~/styles/my_photo_2024.jpg
INFO  rnm: dry run: 1 rename(s) planned, nothing changed
```

## Troubleshooting

| Message | Cause and fix |
| --- | --- |
| `a directory is required` | Give `rnm` the folder to tidy: `rnm -n ~/Downloads`. |
| `not a directory: ~/missing` | The path does not exist or is a file. Check it. |
| `conflict (…)` during rollback | The file at the new name is not the one `rnm` renamed, or the original name is taken again. Check it, then use `--force` if you are sure. |
| `no recorded run matches: …` | The journal ID is wrong or the journal was removed. List the runs with `rnm --history`. |
| `another rnm process holds the lock` | Another run or rollback is active. Wait for it to finish. |
| Nothing is renamed | Every name is already in the style, or excluded. Preview with `rnm -n` and check `rnm.filter`. |
| Two files became `a-b.txt` and `a-b-1.txt` | Their new names clashed. `rnm` never overwrites; it adds a number before the extension. |
| `invalid …/rnm.toml: … rnm.case: must be one of: …` | The style name is wrong. Use `kebab`, `snake`, `camel`, `pascal` or `screaming_snake`. |

## Next steps

- [Set up hop in your shells](05-set-up-hop.md): the next guide.
- [rnm reference](../03-reference/05-rnm.md): every option and setting.
- [Safety: journals and rollback](../04-explanation/03-safety.md#rnm-journals-and-rollback): how the journal makes undo reliable.

---

[← Previous: Schedule updates, pulls and backups with mnn](03-schedule-jobs.md) · [Index](../README.md) · [Next: Set up hop in your shells →](05-set-up-hop.md)
