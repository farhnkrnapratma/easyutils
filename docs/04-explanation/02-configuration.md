# Configuration and the config cache

This page explains how the tools read their configuration files, why they are strict about them, and how the config cache keeps them fast. For the list of settings, see each tool's reference page.

## Optional files, safe defaults

Every setting has a default, so no tool needs a configuration file. You add one when you want to change something, and `TOOL --gen-config` gives you a starting point with every common setting written out. It never overwrites an existing file, so running it again is harmless.

## Why mistakes stop the tool

A typo in a configuration file usually fails silently: the program ignores the key, and you wonder why your setting has no effect. easyutils does the opposite. An unknown key, a value of the wrong type or a value outside the allowed list stops the tool with exit status 78, and the message names the file and the key:

```text
ERROR mnn: invalid ~/.config/easyutils/mnn.toml: ~/.config/easyutils/mnn.toml: unknown setting 'mnn.paralel'
```

You find the mistake the first time, not weeks later. To make sure a broken file never locks you out, `--help`, `--version`, `--gen-config` and the `--self-*` options don't read it.

## Why some files are refused

A configuration file decides what a tool runs: which package managers `mnn` calls, which commands a `run.toml` starts. If another user could change it, they could make your tools run their commands as you. So a file is refused when it is a symbolic link, owned by someone else, or writable by group or others (a group that is only yours is fine). The same rule applies to a project's `run.toml`.

## Precedence

When the same setting comes from several places, the most specific wins:

1. the command line (for example `-P`, `--color`, `run -s`),
2. the environment (`MNN_CFG_*`, `RNM_CFG_*`, `NO_COLOR`, and for `run` a variable already set in your shell),
3. the configuration file,
4. the built-in default.

## The config cache

Parsing and checking TOML in pure Bash takes about 100 ms. That is fine for `mnn`, but `hop init` runs in every new terminal, and you would feel 100 ms each time. So each tool keeps the checked result in `~/.local/state/easyutils/TOOL/config.cache` and reuses it.

The cache is keyed on three things:

- the exact text of your configuration file (not its date, so it is never stale after an edit),
- the list of settings the tool knows,
- the easyutils version.

When any of them changes, the tool parses the file again and writes a new cache. That is why `hop init` adds only about 35 ms to a new shell.

The cache is read as data, never run as shell code. A cache that is missing, damaged, or writable by anyone else is ignored and rebuilt. Deleting it is always safe:

```sh
rm ~/.local/state/easyutils/*/config.cache
```

## Next steps

- [Safety: trust, journals and verified installs](03-safety.md)
- [Shared options, files and exit codes](../03-reference/01-common.md#configuration-files)

---

[← Previous: How easyutils is built](01-design.md) · [Index](../README.md) · [Next: Safety: trust, journals and verified installs →](03-safety.md)
