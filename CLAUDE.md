## Git workflow

This repo uses **git-flow-next** (classic preset — https://git-flow.sh/). The config is committed in `.gitflow`; on a fresh clone run `git flow config sync` to activate it (and create `develop` with `git branch develop origin/develop` if it is missing locally), then `bun install` to install the commitlint tooling and the git hooks.

- `main` — release only. Never commit directly; only `release/*` and `hotfix/*` branches merge into it (and get tagged).
- `develop` — integration branch. `feature/*` and `bugfix/*` branch from and merge back into it.
- `release/<name>`, `hotfix/<name>` — merge into `main` and are tagged `vX.Y.Z`.

**Always sign off commits** (`git commit -s ...`). Commit messages follow [Conventional Commits](https://www.conventionalcommits.org), enforced by commitlint (`commitlint.config.ts`) in the `commit-msg` hook and in CI.

## Project

easyutils is five Bash 4.4+ tools (`bin/run`, `bin/mnn`, `bin/rnm`, `bin/audit`, `bin/hop`) on one library:

- `lib/std/*.sh` — shared modules. Public functions are `std::<module>::<fn>`, private ones `_std_<module>_<fn>`, globals `STD_*`. Load modules with `std::core::import <module>...`, never `source` them directly.
- `lib/mnn/*.sh`, `lib/rnm/*.sh`, `lib/hop/*.sh` — tool-only modules (`mnn::<module>::<fn>`, `rnm::core::<fn>`, `hop::<module>::<fn>`).
- `lib/std/boot.sh` — the bash version and POSIX-mode checks. Each tool's first lines only locate the library, in POSIX sh, and source it.
- `install.sh` — the release installer. It must stay bash 3.2 safe (no associative arrays, namerefs, `mapfile` or `${x,,}`), and nothing may run before `main "$@"` on its last line.
- `share/man/man1/`, `share/completions/{bash,zsh,fish,nu}/` — keep them in sync with every flag change; `tests/docs` checks it.

Rules:

- Every tool shares the CLI in `man easyutils`: `-h -V -n --no-color --no-log --self-update --self-uninstall --self-purge`, exit codes 0/1/2/78/129/130/143, configuration in `$XDG_CONFIG_HOME/easyutils/<tool>.toml`, state in `$XDG_STATE_HOME/easyutils/<tool>/`. A short flag means the same thing in every tool.
- stdout is for data, stderr for logs through `std::log::*`; show untrusted text with `std::term::safe`/`std::term::show`.
- Temporary files go through `std::fs::mktemp`/`tmpfile`/`tmpdir` so they are cleaned up on exit.
- No comments in code except a one-line why.
- Release version lives only in `lib/std/version.sh` (`EASYUTILS_VERSION`).

## Commands

Use `run` with the repo's `run.toml` (or the commands it wraps): `run check` (lint, format check, man pages, all tests), `run test`, `run test.e2e`, `run fmt`, `run dist`, `run release vX.Y.Z` (local signing, see CONTRIBUTING.md). `nix flake check` runs formatting, the package build and the tests in the sandbox.

## graphify

This project has a knowledge graph at graphify-out/ with god nodes, community structure, and cross-file relationships.

Rules:
- When graphify-out/graph.json exists, use the graph before your first grep, search or source-file read for a codebase question, and put this rule in every subagent prompt that explores code. For a precise structural lookup, run a terse `file:line` command — `graphify def NAME`, `graphify callers NAME` / `graphify callees NAME` (add `--depth 3` for callers of callers), `graphify chain FROM TO`, `graphify importers FILE`, `graphify tests NAME`, or `graphify outline FILE`; `callers` already cross-checks with rg, so do not grep again to confirm. Use `graphify query "<question>"` for a broad question about how a feature spans files. Read raw files only for the lines these commands point to. Use `graphify path "<A>" "<B>"` for relationships and `graphify explain "<concept>"` for focused concepts. When the answer is under a Markdown heading, `graphify section "<heading>"` prints that section's text, so the .md need not be opened. These return a scoped subgraph, usually much smaller than GRAPH_REPORT.md or raw grep output.
- If graphify-out/wiki/index.md exists, use it for broad navigation instead of raw source browsing.
- Read graphify-out/GRAPH_REPORT.md only for broad architecture review or when query/path/explain do not surface enough context.
- After modifying code, run `graphify update .` to keep the graph current (AST-only, no API cost).
- A committed graphify-out/graph.json is rewritten whole on every build, so a large diff to it in a pull request is expected. Do not flag it as churn or suggest skipping the graph rebuild or its hooks.
