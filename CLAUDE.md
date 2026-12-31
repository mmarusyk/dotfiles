# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project overview

A bash dotfiles engine for `ubuntu` and `macos` (anything else exits 3). It must stay **bash 3.2-compatible** so it runs on stock macOS. Entry point: `bin/dots <command> [flags] [app...]`, commands `install update delete configure status doctor self-update`. User-facing docs live in `docs/` (README links to them; keep them in sync with code changes).

- `apps/` — one app per `apps/NAME.sh` (data plus optional `app_*` functions) and/or `apps/NAME/[OS/]CMD.sh` command files
- `configs/NAME/` — config files laid out as under `~`; `configs/NAME/{ubuntu,macos}/` override file by file
- `profiles/*.sh` — `PROFILE=(...)`
- `lib/` — the engine; `lib/runner.sh` runs one app command in a fresh bash process

## How a run works

`bin/dots` parses flags, runs the guards (OS, not root, `.env` parses, lock), resolves targets (CLI apps replace the profile), adds missing `DEPENDS`, sorts them, then runs phases across all apps (`lib/phases.sh`):

| Command | Phases |
|---|---|
| `install` | bootstrap → install → configure → verify |
| `update` | bootstrap → update → verify |
| `delete` | delete → verify (reverse order) |
| `configure` | configure → verify |
| `status` | verify (read-only) |

Each app command is resolved, first match wins: `apps/A/O/C.sh` → `apps/A/C.sh` → `app_C` in `apps/A.sh` → `dots_default_C` (`lib/pkg.sh`, `lib/link.sh`). `dots_next` runs the next level down.

## Key conventions

- Every side effect goes through `run` (dry-run, verbose, masking). Pipes: `run bash -c '…' _ args`. Downloads: `dots_fetch` / `dots_run_script` with a checksum; never `curl | sh`.
- `status` exits 0 when installed and may print a version on stdout. Logs go to stderr.
- App and command scripts run with `set -euo pipefail` in their own process. Don't end a function with `[ … ] && cmd` (a false test fails the caller); use `if`. Don't pipe into `grep -q` (SIGPIPE under `pipefail`); redirect `grep` to `/dev/null`.
- Helpers that assign through `printf -v` use uniquely prefixed locals, because bash scoping is dynamic.
- Empty arrays under `set -u`: `${a[@]+"${a[@]}"}`.
- Not allowed (bash 3.2): `declare -A`, `declare -g`, `mapfile`/`readarray`, `${x,,}`/`${x^^}`, namerefs, `[[ -v ]]`, `|&`, `&>>`, negative array indexes, quoted replacements in `${x//p/"$r"}` (use `_dots_replace`).
- Downloads are verified: pinned commit/version + SHA-256 in the app file (`apps/zsh.sh`, `apps/fonts.sh`, `apps/rtk.sh`, `lib/pkg.sh` for Homebrew), or the checksum the project publishes for rolling releases (`apps/claude.sh` manifest, Google's apt index for `apps/chrome/ubuntu/install.sh`, Orca's release manifest in `apps/orca.sh`). Bumping a pin means updating both lines.

## Adding an app

Data-only app: create `apps/NAME.sh` with `APT=`, `SNAP=` (+ `SNAP_CLASSIC=true`), `BREW=`, `CASK=` and/or `MISE=` (with `DEPENDS=(mise)`), plus `DEPENDS=(...)` if needed, and `CONFIGURE_AS_DEPENDENCY=false` to leave the app's config alone when it is only added as a dependency. The runner unsets these names before loading an app, so the environment (snapd exports `SNAP`) can't leak in. Override a command with `app_CMD()` or `apps/NAME/[OS/]CMD.sh`. An app with no package data must define `status`. Config files go under `configs/NAME/`.

## Tests and linting

```bash
find lib apps profiles tests -type f \( -name '*.sh' -o -name '*.bats' -o -name '*.bash' \) -print0 |
  xargs -0 shellcheck --severity=warning -x install.sh bin/dots
tests/unit.sh                 # bats under bash 3.2 and 5.2, in containers (docker or podman)
tests/unit.sh 3.2             # one version
tests/idempotency.sh          # ubuntu:26.04: install twice, status, delete twice
bin/dots install --dry-run -v # preview on this machine
```

Unit tests use a throwaway `DOTS_ROOT`/`HOME` per test (`tests/unit/helpers.bash`); run engine code through `dots_sh` or `runner`, never by sourcing `lib/run.sh` into bats (it would replace bats' `run`).

## Git commit messages

One sentence, maximum 12 words.
