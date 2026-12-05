# Usage

```
dots <command> [flags] [app...]
```

## Commands

| Command | What it does |
|---|---|
| `install` | bootstrap → install → configure → verify |
| `update` | upgrade each app's own packages, then verify. Never a full system upgrade |
| `delete` | remove apps and their configs, in reverse dependency order |
| `configure` | link and render configs, then verify |
| `status` | installed state, version and config state for each app (read-only) |
| `doctor` | check this machine and the repo (read-only) |
| `self-update` | fast-forward this repo to its remote. Run `dots install` afterwards |

## Flags

| Flag | |
|---|---|
| `-p, --profile <name>` | profile from `profiles/` (default: `default`) |
| `-n, --dry-run` | show the plan; read-only checks still run |
| `-v, --verbose` | print every command run |
| `-y, --yes` | accept every prompt |
| `-c, --continue-on-error` | keep going after a failed app, skipping apps that depend on it |
| `-h, --help` | show help |

App names on the command line replace the profile: `dots install git zsh`. For `install`, `update` and `configure`, missing dependencies are added with a warning, and an added dependency such as `git` keeps your existing config (it is installed but not configured unless you name it). The final check still requires such a dependency to be installed, but does not check its configs. `delete` refuses to remove an app that another installed app still needs.

## Exit codes

| Code | Meaning |
|---|---|
| `0` | all OK |
| `1` | at least one app failed. For `status`: something is not installed or has drifted |
| `2` | usage error (unknown command, flag, app or profile) |
| `3` | environment error (unsupported OS, running as root, another run holds the lock) |

## The report

Each `install`, `update`, `delete` and `configure` run ends with a report:

```
dots install · profile default · ubuntu 24.04 x86_64 · 41s
APP     RESULT    DETAIL
core    ok        already installed
git     changed   installed 1:2.43.0 · 1 config rendered
zsh     changed   installed 5.9 · 2 configs linked · login shell → /usr/bin/zsh
Summary: 1 ok · 2 changed · 0 failed · 0 skipped
```

Results are `ok`, `changed`, `failed`, `skipped` or `unsupported` (no package or install script for this OS). If an app fails, the run stops and prints the report, unless `--continue-on-error` is set.

`status` prints its own table instead: installed, version, config state (`linked`, `drift`, `missing`, `stale` or `none`) and overall OK. Add `-v` to see each config file.

## Your details: `.env`

Copy `.env.example` to `.env` (git-ignored) and fill in `DOTS_NAME` and `DOTS_EMAIL`. If you skip this, dots asks for them and saves the answers to `.env` with mode `600`. An environment variable with the same name wins over `.env`. When configuring `git`, a name or email still missing is taken from your global git config (`git config --global user.name` and `user.email`) before dots asks; that value is used for the render only and is not saved to `.env`.

`.env` is read as plain `KEY=VALUE` text and never run: no `export`, no `$VAR`, no `$(…)`. Values of keys ending in `_TOKEN`, `_KEY`, `_SECRET` or `_PASSWORD` show as `***` in all output and logs.

Where a value comes from, in order:

```mermaid
flowchart LR
  k(["KEY needed"]) --> e{"set in the<br/>environment?"}
  e -- yes --> use["use it"]
  e -- no --> f{"set in .env?"}
  f -- yes --> use
  f -- no --> t{"terminal<br/>to ask on?"}
  t -- yes --> ask["ask, save to .env<br/>(mode 600)"] --> use
  t -- no --> fail["the app fails:<br/>set KEY in .env"]
```

`--yes` accepts yes/no prompts but can't make up a name or email. Without a terminal and without `--yes`, a yes/no prompt fails that app with a hint.

## Protected apps

`core` and `ssh` are protected: `delete` skips them unless you name them, and even then asks first (`--yes` answers). SSH keys are moved to the backups folder, never deleted.

## Profiles

Each file in `profiles/` sets `PROFILE=(...)`. Add a file to add a profile:

```bash
# profiles/work.sh
PROFILE=(core git zsh mise nodejs)
```

```bash
dots install --profile work
```
