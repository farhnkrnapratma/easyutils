# How easyutils is built

This page explains the ideas behind easyutils: why it is plain Bash, what the four tools share, and why their output is split the way it is. Read it when you want to understand the tools, not to get a task done; the [guides](../README.md#guides) do that.

## Plain Bash, nothing else to install

Each tool is a Bash script, and they need bash 4.4 or newer and the usual system utilities. There is no Python, Node or compiled runtime to install, which is why the installer can put them on almost any Linux, macOS or BSD machine in seconds, and why they keep working when a language runtime on the machine is broken or being upgraded (the moment `mnn` is most needed).

The cost is speed: Bash is slow at parsing. The tools work around that where it matters; see [the config cache](02-configuration.md#the-config-cache).

## One library, four tools

The tools share one library under `lib/std/`. It gives each of them the same:

- **command line**: `-h`, `-V`, `-n`, `--no-color`, `--no-log`, `-c` and the `--self-*` options mean the same in every tool, and a short option never means two things;
- **configuration**: one TOML parser, one way of checking files, one folder (`~/.config/easyutils/`);
- **logs and state**: one folder per tool under `~/.local/state/easyutils/`;
- **exit codes**: 0, 1, 2 and 78 mean the same in every tool;
- **safety rules**: refusing root, escaping untrusted text, cleaning up temporary files.

So once you know one tool, you know how the others behave. The [shared reference](../03-reference/01-common.md) lists it all in one place.

## Data on stdout, messages on stderr

Every tool writes its result (a list, a plan, a path, a command's output) to standard output, and everything else (progress, warnings, errors, the `$ command` lines of `run`) to standard error. That makes the tools easy to use in scripts:

```sh
rnm -n ~/tree > plan.txt
```

`plan.txt` gets only the `[rename]` lines; the `INFO` messages still appear on your terminal. Likewise `exec "$(hop)"` works because the menu is drawn on the terminal and only the chosen path is printed.

## Dry runs are real previews

`-n` does not guess. It builds the same plan the real run would carry out, and then stops before changing anything: no file is renamed, no package manager is told to upgrade, no lock, log or journal is written. When a package manager can check for updates without changing anything, `mnn -n` even runs that check. So a dry run is the safest way to learn what a tool is about to do.

## Never as root

None of the tools runs as root. `mnn` needs root only for system package managers, so it asks for it per command through `sudo` or `doas`, and only when you are at a terminal to type the password. Everything else (your packages, your files, your shells) belongs to you, and running it as root would only create files you can't edit later.

## Next steps

- [Configuration and the config cache](02-configuration.md)
- [Safety: trust, journals and verified installs](03-safety.md)

---

[← Previous: hop](../03-reference/06-hop.md) · [Index](../README.md) · [Next: Configuration and the config cache →](02-configuration.md)
