# Apps and configs

## Apps

The default profile installs every app below except `docker` and `kvm`; install them by name (`dots install docker kvm`). Arrows point from an app to what it needs, so dependencies install first and are deleted last:

```mermaid
flowchart BT
  git --> core
  zsh --> core
  zsh --> git
  fonts --> core
  mise --> core
  nodejs --> mise
  bun --> mise
  dotnet --> mise
  ruby --> mise
  elixir --> mise
  rust --> mise
  orca --> git
  claude --> core
  claude --> rtk
  codex --> core
  ssh
  vscode
  ghostty
  chrome
  obsidian
  docker
  kvm
  classDef protected stroke-dasharray: 5 3
  class core,ssh protected
```

Dashed boxes are protected apps.

| App | What it sets up | Ubuntu | macOS |
|---|---|---|---|
| `core` | base tools: build-essential, curl, wget, unzip, gnupg, jq, and the OpenSSL and ncurses headers for tools mise compiles. Protected | apt | Homebrew (curl, wget, jq) |
| `ssh` | an [ECDSA P-521 key](#ssh-keys), created once. Protected. Delete moves the pair to the backups folder | apt (openssh-client) | built in |
| `git` | git, plus `~/.gitconfig` rendered with your name and email (from the environment, `.env`, your global git config, or a prompt; not touched when git is only added because another app needs it) | apt | Homebrew |
| `zsh` | zsh, oh-my-zsh (pinned), `~/.zshrc`, and zsh as your login shell | apt | Homebrew |
| `fonts` | Iosevka Nerd Font | pinned release in `~/.local/share/fonts` | cask |
| `mise` | the mise version manager | mise's apt repo | Homebrew |
| `nodejs` | Node.js LTS | mise | mise |
| `bun` | Bun (latest) | mise | mise |
| `dotnet` | .NET SDK 10 | mise | mise |
| `ruby` | Ruby (latest) | mise | mise |
| `elixir` | Erlang and Elixir (latest) | mise | mise |
| `rust` | Rust on the stable channel (mise sets up rustup in `~/.rustup` and `~/.cargo`), plus pkg-config, and openssl@3 on macOS, for crates that link C libraries; on Ubuntu the linker and OpenSSL headers come from `core`, on macOS the linker from the Xcode command-line tools and the headers from openssl@3. `update` runs `rustup update stable` when rustup reports a newer release; `delete` removes rust from the global mise config and leaves the toolchain in `~/.rustup`, `~/.cargo`, pkg-config and openssl@3 | mise, apt (pkg-config) | mise, Homebrew (pkg-config, openssl@3) |
| `rtk` | rtk, plus `~/.config/rtk/config.toml` | pinned release in `~/.local/bin` | Homebrew |
| `claude` | Claude Code, plus `~/.claude/settings.json` and the status line script. Its settings call the rtk hook. Pick the status line segments (model, effort, thinking, fast mode, output style, agent, context bar and window size, session and today's cost, elapsed time, user@host, folder, branch) and their colors in `~/.claude/statusline.conf` | native build, checked against Anthropic's manifest | same |
| `codex` | OpenAI Codex CLI in `~/.local/bin` and [merged preferences](#codex-settings) in `~/.codex/config.toml`. `update` runs `codex update`. `delete` removes the standalone CLI and keeps settings, credentials and sessions in `~/.codex` | latest stable native build, with the installer checked against the GitHub release SHA-256 | same |
| `vscode` | VS Code, a copied `settings.json`, and the vim, Claude Code, and C# Dev Kit extensions | snap | cask |
| `ghostty` | Ghostty, plus `~/.config/ghostty/config.ghostty`; on Ubuntu also the default terminal (`~/.config/xdg-terminals.list`, used by Ctrl+Alt+T and "Open in Terminal") | snap | cask |
| `orca` | [Orca](https://github.com/stablyai/orca), an IDE for running coding agents in git worktrees. On Ubuntu the package is `orca-ide` (`orca` there is the GNOME screen reader); `update` installs a newer release when there is one. On macOS the app updates itself | latest release's `.deb`, checked against the release manifest | cask from `stablyai/orca` |
| `chrome` | Google Chrome (x86_64 only on Ubuntu) | Google's `.deb`, checked against Google's apt index; then Google's own apt source | cask |
| `obsidian` | Obsidian | snap | cask |
| `docker` | [Docker Engine](https://docs.docker.com/engine/install/ubuntu/) with `docker compose` and `docker buildx`; `install` first removes Ubuntu's conflicting packages (`docker.io`, `containerd`, `runc`, `podman-docker` and others) and adds you to the `docker` group (log out and back in for it to apply), which gives root-equivalent access; `status` also needs you in the group; `delete` takes you out of it, purges the packages and removes the apt source and key, and keeps images, containers and volumes in `/var/lib/docker`. Not in the default profile | Docker's apt repo | not supported |
| `kvm` | virtual machines with QEMU, libvirt and virt-manager, plus OVMF (UEFI for guests), swtpm-tools (a TPM for guests such as Windows 11) and cpu-checker (`kvm-ok`); `install` adds you to the `libvirt` and `kvm` groups (log out and back in for them to apply) and warns when `/dev/kvm` is missing, which means virtualization is off in the BIOS/UEFI; `status` also needs you in `libvirt`; `delete` removes only libvirt, virt-manager and virtinst and takes you out of `libvirt`, keeping QEMU, OVMF, swtpm-tools, cpu-checker, the `kvm` group and the VM disks in `/var/lib/libvirt`, because other software (Claude Desktop, GNOME Boxes) depends on them. Not in the default profile | apt (x86_64 only) | not supported |

## SSH keys

`dots install ssh` creates `~/.ssh/id_ecdsa` and `~/.ssh/id_ecdsa.pub` with `DOTS_EMAIL` as the comment. Enter a nonempty passphrase at the OpenSSH prompt to encrypt the private key with 200 key derivation rounds. Leaving it blank saves the key unencrypted.

Dots reuses an existing `id_ecdsa` regardless of its curve or passphrase. It leaves Ed25519 keys alone. If you previously used Ed25519, register the new `id_ecdsa.pub` with your SSH services before switching keys.

For unattended installs, supply an existing `id_ecdsa` or set `SSH_ASKPASS_REQUIRE=force` and point `SSH_ASKPASS` at an executable that returns your passphrase. If the helper leaves the new key unencrypted, dots moves the pair to backups and fails the install. `--yes` only answers confirmation prompts.

## Adding an app

An app exists if `apps/NAME.sh` or `apps/NAME/` exists. Most apps are data only:

```bash
# apps/ripgrep.sh
DEPENDS=(core)     # other apps; added automatically if missing
APT="ripgrep"      # ubuntu packages (space-separated)
BREW="ripgrep"     # macOS formulae
```

| Field | |
|---|---|
| `DEPENDS=(...)` | other apps this one needs |
| `APT` | Ubuntu packages |
| `SNAP`, `SNAP_CLASSIC=true` | Ubuntu snaps, and whether they need `--classic` |
| `BREW`, `CASK` | macOS formulae and casks |
| `MISE` | global mise tools on both OSes, e.g. `"ruby@latest"`; add `DEPENDS=(mise)` |
| `APT_KEY`, `APT_REPO` | a third-party apt repo; `%KEY%` and `%ARCH%` in `APT_REPO` are filled in |
| `BREW_TAP` | a Homebrew tap |
| `PROTECTED=true` | delete only when named, and confirmed |
| `CONFIGURE_AS_DEPENDENCY=false` | when only added as a dependency, skip configure and leave the config as it is (the report says why); named or in the profile, it is configured as usual |
| `COPY=(path ...)` | config files to copy instead of symlink |
| `MERGE=(path ...)` | config files handled by `app_merge_config` on apply and status checks. Override `app_merge_target` to resolve a custom location |

App data is read only from the app file; variables with the same names in your environment are ignored. An app with no package data on an OS and no install script is reported as `unsupported` there and skipped. An app with no package data at all must define `status`; `doctor` and the tests check this.

## Overriding a command

For command `C` of app `A` on OS `O`, the first of these that exists runs:

1. `apps/A/O/C.sh`
2. `apps/A/C.sh`
3. the function `app_C` in `apps/A.sh`
4. the engine default

```mermaid
flowchart TD
  start(["dots runs command C for app A on OS O"]) --> l1{"apps/A/O/C.sh<br/>exists?"}
  l1 -- yes --> r1["run it"]
  l1 -- no --> l2{"apps/A/C.sh<br/>exists?"}
  l2 -- yes --> r2["run it"]
  l2 -- no --> l3{"app_C defined<br/>in apps/A.sh?"}
  l3 -- yes --> r3["run it"]
  l3 -- no --> r4["engine default<br/>dots_default_C"]
  r1 -. dots_next .-> l2
  r2 -. dots_next .-> l3
  r3 -. dots_next .-> r4
```

Inside any level, `dots_next` runs the next level down, so an override can add to the default instead of replacing it:

```bash
app_configure() {
  dots_next          # link configs/A/ as usual
  run some-extra-step
}
```

Commands are `bootstrap`, `install`, `update`, `delete`, `configure` and `status`. `status` exits 0 when installed and may print a version. Each command runs in a fresh bash process with `set -euo pipefail`.

| Command | Engine default |
|---|---|
| `bootstrap` | writes `APT_KEY`, `APT_REPO` and `BREW_TAP` only if their content differs |
| `install` | installs the missing packages: system packages first, then `mise use -g` for each `MISE` tool |
| `update` | upgrades only the app's own packages, when an upgrade exists (`apt`, `snap refresh`, `brew upgrade`, `mise upgrade` within the configured range) |
| `delete` | removes the configs, then uninstalls the packages (`mise unuse -g` for mise tools) |
| `configure` | links the files under `configs/A/` |
| `status` | all packages installed (`dpkg-query`, `snap list`, `brew list`, `mise ls --global`) |

## What scripts can use

Variables: `DOTS_ROOT`, `DOTS_OS`, `DOTS_OS_VERSION`, `DOTS_ARCH`, `DOTS_DESKTOP`, `DOTS_APP`, `DOTS_DRY_RUN`, `DOTS_YES`, `DOTS_STATE`.

| Helper | |
|---|---|
| `run CMD…` | every side effect goes through this (dry-run, verbose, masking). For pipes: `run bash -c '…' _ args` |
| `dots_fetch URL DEST [SHA256]` | download, check the checksum, move into place |
| `dots_run_script URL SHA256 -- ARGS` | download a script, check it, run it. Never `curl \| sh` |
| `dots_env KEY "Prompt"` | make sure `KEY` has a value, asking and saving it if needed |
| `confirm "msg"` | yes/no prompt; `--yes` answers yes |
| `has CMD`, `dots_require CMD…` | check for commands; `dots_require` fails the app if one is missing |
| `dots_detail "text"` | add text to the app's row in the report |
| `log_info`, `log_ok`, `log_warn`, `log_error` | logging |

## Configs

Files under `configs/A/` go to the same path under `~`. `configs/A/O/path` overrides `configs/A/path`, file by file; the folder names `ubuntu` and `macos` are reserved at the top of `configs/A/`.

| File | How it's placed |
|---|---|
| normal file | symlinked |
| `*.tmpl` | `{{KEY}}` filled from the environment or `.env`, written as a copy. A missing key is an error |
| listed in `COPY` | copied |

Each file is placed like this, so a second run changes nothing:

```mermaid
flowchart TD
  f(["config file → ~/path"]) --> ok{"target already<br/>correct?"}
  ok -- yes --> keep["no change"]
  ok -- no --> miss{"target<br/>missing?"}
  miss -- yes --> place["create parent folders<br/>and place the file"]
  miss -- no --> ours{"still what dots<br/>placed last time?"}
  ours -- yes --> replace["replace it, no backup"]
  ours -- no --> ask{"ask: replace?<br/>(--yes accepts)"}
  ask -- yes --> backup["move the old file to<br/>backups/&lt;run-id&gt;/<br/>then place"]
  ask -- no --> skip["skip; the file stays yours"]
  place --> rec[("record in<br/>links/&lt;app&gt;.list")]
  replace --> rec
  backup --> rec
  keep --> rec
```

"Correct" means our symlink for a linked file, or identical content for a copy or template. A recorded file whose source has gone from the repo is removed, if it's still the one dots placed.

`delete` removes only symlinks into the repo and copies that still match what dots placed, then offers to restore the latest backup. Copies you edited are left in place with a warning.

### Claude settings

`dots install claude`, `dots configure claude` and `dots update claude` merge
`configs/claude/.claude/settings.json` into a private, regular file at
`~/.claude/settings.json`. The status line files stay symlinked. Edit the
repository file to change shared preferences, then run `dots configure claude`.

Shared preferences win. The merge keeps additional local deny rules, Orca
hooks, prompt acknowledgements and other device-specific keys. It installs
the RTK Bash hook once. Removing a key or deny rule from the defaults leaves
existing local values in place. Orca supplies its own hooks on each device.
`dots delete claude` leaves the local settings file in place.

### Codex settings

`dots install codex`, `dots configure codex` and `dots update codex` merge
`configs/codex/.codex/config.toml` into a private file at
`${CODEX_HOME:-~/.codex}/config.toml`. The shared file sets
`model_reasoning_effort = "high"`. Model selection, project trust, Orca hook
state and other local settings stay on each machine.

Edit the shared file to manage additional top-level strings, integers or
booleans, then run `dots configure codex`. Shared values win. Removing a key
from the shared file leaves its local value in place. The merge preserves
comments and tables and stops if it cannot safely edit the TOML.
`dots delete codex` keeps the merged file.

The merge uses Python 3.11 or newer for TOML validation. Install and update
request Python through apt or Homebrew if a suitable interpreter is missing.
