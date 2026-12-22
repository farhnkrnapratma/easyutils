# Usage

## Conventions

Every tool answers `-h`, `-V`, `-n`, `--no-color` and `--self-update`, writes its configuration to `$XDG_CONFIG_HOME/easyutils/<tool>.toml` and its logs and state to `$XDG_STATE_HOME/easyutils/<tool>/`, and uses the same exit codes: 0 success, 1 failure, 2 usage error, 78 configuration error, 130/143 interrupted. See `man easyutils`.

## Examples

```sh
run --init && run          # create a starter run.toml and list its targets
run test lint              # run two targets in parallel
mnn -n                     # show which package managers would be updated
mnn schedule install       # install the jobs from ~/.config/easyutils/mnn.toml
rnm -n ~/Downloads         # preview renaming to kebab-case
rnm --rollback last        # undo the last rename
audit -a ~/secrets         # report permission problems without changing them
```

Each tool has a manual page: `man run`, `man mnn`, `man rnm`, `man audit`, `man hop`.
