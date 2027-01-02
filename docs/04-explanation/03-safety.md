# Safety: trust, journals and verified installs

Three of easyutils' jobs can go badly wrong: running a project's commands, renaming a whole folder, and installing software. This page explains what each tool does to protect you, so you know what you can rely on.

## run trust

A `run.toml` is a list of commands. If you clone a project and type `run test`, you run whatever the file says, and you may not have read it. So `run` only runs a project file you have trusted.

- The first time, and after every change to the file, `run` shows every command in the file, with their variables, marks the ones it is about to run, and asks. A yes trusts the whole file, so later targets run without asking until the file changes.
- Your answer is stored as a hash of the file's path and content in `~/.local/state/easyutils/run/trusted`. Any edit, even one character, changes the hash, so `run` asks again.
- Without a terminal nobody can answer, so `run` refuses, unless you pass `--trust`. Use `--trust` only where you control the file, such as your own CI.
- Looking is always free: listing (`run`, `--list`, `--targets`) and dry runs (`-n`) never ask and never run anything.

Variables that change how commands are run (`PATH`, `HOME`, `IFS`, `BASH_ENV`, `LD_*` and similar) are refused in `run.toml` and with `--set`, so a project file cannot quietly change which programs your commands find.

## rnm journals and rollback

Renaming hundreds of files is easy to get wrong and hard to undo by hand. `rnm` makes every run undoable.

**Plan first.** `rnm` computes every new name before it renames anything. The plan `-n` prints is the plan the real run uses.

**Journal before acting.** Before the first rename, `rnm` writes the whole plan to a journal in `~/.local/state/easyutils/rnm/journal/`, and it records each step before and after it runs. If the run is stopped halfway, by Ctrl+C, a crash, a power cut or `kill -9`, the journal still says exactly which renames happened.

**Deepest first.** Files are renamed before the folders that contain them, so every path in the plan is still valid when its turn comes.

**Restore only what it renamed.** Rollback moves a file back only when the file at the new name is the same file `rnm` renamed: same device and same inode. If you replaced it with a new file, or something else took the old name, rollback reports a conflict and leaves both alone. `--force` overrides this after you have looked.

**Never overwrite.** When two names would clash, the later one gets a number (`a-b-1.txt`). Every move, including each rollback step, refuses to replace a file, so a file another program creates at the same name while `rnm` runs is kept, and the move is reported as failed. Rollback is safe to run twice.

## mnn and package managers

`mnn` runs other programs that change your system, so it is careful about which programs it runs:

- A target is available only when its command is in a trusted folder and, for system commands, is owned by root and not writable by others. A command someone dropped into a folder on your `PATH` is not picked up.
- Root is used per command, through `sudo` or `doas`, only at a terminal.
- The first Ctrl+C lets the running package manager finish, so no upgrade is stopped halfway.
- Each step has a time limit, so a package manager stuck on a dead network does not hang the run forever.
- Before each run, package lists are saved, so `mnn rollback` can tell you how to get back to the versions you had.

## Verified installs

The installer refuses to install anything it cannot check:

1. Every release publishes checksum files, and the checksum file is signed with the release key `440D2C6DF110AF257A97C26507723A92A04788B3`. The key is built into the installer and published in [`KEYS`](../../KEYS).
2. With `gpg` installed, the installer checks the signature; with `--verify-signature`, it refuses to go on without `gpg`.
3. It checks the archive against the strongest checksum it can: SHA-512, then BLAKE2, then SHA-256. A damaged or changed archive stops the install.
4. It starts the new version once before linking it. If that fails, your previous version stays active.
5. It only removes links it created itself, listed in its `MANIFEST`. A file of yours with the same name is left alone, or moved to a backup folder with `--force`.

For a system-wide install, it also refuses folders under `/usr/local` that are links, not owned by root, or writable by others, because every user on the machine would run what is in them.

## Untrusted text on your terminal

File names, command lines and other programs' output can contain control characters that change your terminal (move the cursor, rewrite the title, hide text). Every tool escapes them before showing them, so a crafted file name shows up quoted, such as `$'\E[…'`, instead of acting on your terminal. In log messages each control character becomes `?`.

## Next steps

- [Index](../README.md)
- To report a security problem, follow [SECURITY.md](../../SECURITY.md).

---

[← Previous: Configuration and the config cache](02-configuration.md) · [Index](../README.md)
