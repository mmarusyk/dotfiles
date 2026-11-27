# How it works

## Components

The engine runs as two kinds of process. The **engine process** (`bin/dots`) parses flags, runs the guards, orders the apps and drives the phases. Every app command runs in its own **app process** (`lib/runner.sh`), which loads that app's data and runs the first matching level of the command. A fresh process per command keeps apps isolated, and keeps `set -e` working (bash ignores it inside functions called from `if`).

```mermaid
flowchart LR
  user([you]) --> dots

  subgraph engine["engine process"]
    dots["bin/dots<br/>flags · dispatch"]
    guard["guard.sh<br/>root · lock · sudo · traps"]
    deps["deps.sh<br/>DEPENDS · order"]
    cmds["commands/*.sh"]
    phases["phases.sh"]
    report["report.sh"]
    dots --> guard
    dots --> deps
    dots --> cmds
    cmds --> phases
    phases --> report
  end

  subgraph app["app process, per command"]
    runner["runner.sh"]
    resolve["resolve.sh<br/>lookup chain"]
    custom["apps/A/O/C.sh<br/>apps/A/C.sh<br/>app_C()"]
    defaults["engine defaults<br/>pkg.sh · link.sh"]
    runner --> resolve
    resolve --> custom
    resolve --> defaults
    custom -. dots_next .-> defaults
  end

  phases -- "bash runner.sh APP CMD" --> runner
  deps -- "runner.sh APP _info" --> runner

  defaults --> pm[("apt · brew")]
  defaults --> home[("~ · ~/.local/state/dots")]
  env[(".env")] -.-> runner
```

Both processes also load the shared helpers: `log.sh`, `os.sh`, `run.sh` and `env.sh`.

## A run, step by step

This is `dots install` for one app; every app goes through each phase before the next phase starts.

```mermaid
sequenceDiagram
  autonumber
  actor You
  participant D as bin/dots
  participant P as phases.sh
  participant R as runner.sh (app process)
  participant S as system

  You->>D: dots install
  D->>D: guards: OS, not root, .env parses, lock
  D->>R: _info for each app
  R-->>D: DEPENDS, PROTECTED, supported
  D->>D: add missing deps, sort, sudo -v
  D->>P: bootstrap phase
  P->>S: package manager ready, ~/.local/bin/dots
  P->>R: APP bootstrap
  R->>S: apt key / repo / tap (only if different)
  P->>S: one apt-get update if a source changed
  D->>P: install phase
  P->>R: APP status
  alt already installed
    R-->>P: exit 0, version
  else not installed
    R-->>P: exit 1
    P->>R: APP install
    R->>S: apt-get install / brew install
  end
  D->>P: configure phase
  P->>R: APP configure
  R->>S: link, render, copy configs
  D->>P: verify phase
  P->>R: APP status, APP _configstatus
  P-->>You: report
```

## Phases

| Command | Phases |
|---|---|
| `install` | bootstrap → install → configure → verify |
| `update` | bootstrap → update → verify |
| `delete` | delete → verify (reverse dependency order) |
| `configure` | configure → verify |
| `status` | verify (read-only) |

- **Bootstrap** makes the package manager ready (Xcode command-line tools and Homebrew on macOS; `ca-certificates`, `curl` and `gpg` on Ubuntu), links `~/.local/bin/dots` to the repo, and runs each app's `bootstrap` step. Then it runs one `apt-get update` if an apt source changed, on a fresh system with no package lists, or for `update` (to see new versions). `update` skips apps that are not installed.
- **Install** skips apps that are already installed. **Update** and **delete** skip apps that are not installed.
- **Verify** checks each app that took part. After `install` and `update` the app must be installed; after `delete` it must not be. Config links are checked too: drift is noted in the report but does not fail the app. Dry-run skips verify, since nothing changed.

`install`, `update` and `configure` add missing dependencies to the target list with a warning; `delete` and `status` don't.

### When an app fails

```mermaid
flowchart TD
  A["app command fails"] --> B["mark the app failed"]
  B --> C{"--continue-on-error?"}
  C -- no --> D["skip every app not reached yet"]
  D --> E["print the report, exit 1"]
  C -- yes --> F["skip apps that depend on it<br/>(for delete: apps it needs)"]
  F --> G["continue with the next app"]
  G --> H["exit 1 at the end"]
```

Either way, an app that failed in one phase takes no part in later phases.

## Files

| File | Role |
|---|---|
| `bin/dots` | CLI entry: flags, guards, dispatch |
| `install.sh` | first-run installer: installs git, clones the repo, runs `dots install` |
| `lib/log.sh` | logger and secret masking |
| `lib/os.sh` | OS detector |
| `lib/run.sh` | `run`, `dots_fetch`, `dots_run_script`, `confirm`, `has` |
| `lib/env.sh` | `.env` parser and `dots_env` |
| `lib/resolve.sh` | command resolver and config resolver |
| `lib/deps.sh` | app metadata, dependency expansion and ordering |
| `lib/pkg.sh` | apt and Homebrew adapters and the engine defaults |
| `lib/link.sh` | config linker: link, render, copy, backup, unlink |
| `lib/guard.sh` | root check, lock, sudo keepalive, traps |
| `lib/report.sh` | results and the terminal report |
| `lib/phases.sh` | the phases, run across all apps |
| `lib/runner.sh` | runs one app command in a fresh bash process |
| `lib/commands/*.sh` | one file per command |

## State

State lives in `~/.local/state/dots`:

| Path | |
|---|---|
| `links/<app>.list` | every file dots placed: mode, target, source, checksum |
| `backups/<run-id>/` | files dots replaced, and SSH keys on delete |
| `logs/` | the last 10 runs that changed something, with verbose detail |
| `lock/` | the PID of the running dots; a lock whose process died is cleared |
| `apt-update-pending` | an apt source changed and `apt-get update` hasn't succeeded yet |

## Safety

- dots refuses to run as root. If a run needs sudo, it asks once and keeps it alive until dots exits. Dry-run never asks.
- Every side effect goes through `run`, so dry-run changes nothing while status checks still run.
- Downloads are checked against a checksum, either one the project publishes or one pinned in the app file. Upstream installers (oh-my-zsh, Homebrew) are pinned to a commit and checksum.
- A trap prints the report even when something fails unexpectedly, and always releases the lock.

## bash 3.2

The engine runs on bash 3.2 so it works on stock macOS. That rules out `declare -A`, `declare -g`, `mapfile`, `${x,,}`, namerefs, `[[ -v ]]`, `|&`, `&>>` and negative array indexes. Each app's data is loaded in its own process, so plain variables are enough.
