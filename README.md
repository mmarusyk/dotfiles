# Dotfiles

A small bash engine that sets up Ubuntu and macOS machines: it installs apps, links their configs, and can update or remove them again. Every command is idempotent: a second run changes nothing. It runs on bash 3.2, so it works on stock macOS with nothing extra.

**Review the code and remove anything you don't want before running it.**

## Install

```bash
curl -fsSL https://raw.githubusercontent.com/mmarusyk/dotfiles/master/install.sh -o install.sh
bash install.sh
```

`install.sh` installs git if it's missing, clones this repo to `~/.dotfiles` (set `DOTS_DIR` to change that), and runs `dots install`. Afterwards `dots` is on your `PATH` at `~/.local/bin/dots`. To preview first, clone the repo and run `bin/dots install --dry-run`.

Set `DOTS_NAME` and `DOTS_EMAIL` in `.env` (copy `.env.example`), or dots takes them from your global git config, or asks for them.

## Usage

```bash
dots install                 # install the default profile
dots install git zsh         # just these apps (and what they depend on)
dots status                  # what's installed and linked
dots update                  # upgrade each app's own packages
dots delete ruby             # remove an app and its configs
dots doctor                  # check this machine and the repo
dots self-update             # pull the latest version of this repo
```

The default profile installs `core ssh git zsh fonts mise nodejs bun dotnet ruby elixir rust rtk claude codex vscode ghostty orca chrome obsidian`; see [Apps and configs](docs/apps.md).

## Docs

- [Usage](docs/usage.md): commands, flags, exit codes, the report, `.env`, profiles
- [Apps and configs](docs/apps.md): every app, adding an app, overriding commands, config files
- [How it works](docs/architecture.md): phases, engine files, state and safety
- [Tests](docs/testing.md): unit tests, the idempotency test and CI
