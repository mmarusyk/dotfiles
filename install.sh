#!/usr/bin/env bash
# First-run installer: installs git if it is missing, clones the repo to
# ~/.dotfiles (override with DOTS_DIR), then runs `bin/dots install`.
#
#   curl -fsSL https://raw.githubusercontent.com/mmarusyk/dotfiles/master/install.sh -o install.sh
#   bash install.sh [dots install flags, e.g. --yes]
#
# Override the source with DOTS_REPO. An existing clone at DOTS_DIR is reused.
set -euo pipefail

DOTS_REPO=${DOTS_REPO:-https://github.com/mmarusyk/dotfiles.git}
DOTS_DIR=${DOTS_DIR:-$HOME/.dotfiles}

say() { printf '==> %s\n' "$*"; }
die() {
  printf 'error: %s\n' "$1" >&2
  exit "${2:-1}"
}

if [ "$(id -u)" = 0 ]; then die "run install.sh as your normal user, not root" 3; fi

case $(uname -s) in
  Darwin)
    # git comes with the Xcode command-line tools.
    if ! xcode-select -p >/dev/null 2>&1; then
      xcode-select --install || true
      die "finish installing the Xcode command-line tools, then run install.sh again" 3
    fi
    ;;
  Linux)
    grep -q '^ID=ubuntu' /etc/os-release 2>/dev/null || die "unsupported OS; dots supports ubuntu and macos" 3
    if ! command -v git >/dev/null 2>&1; then
      say "installing git"
      sudo apt-get update
      sudo env DEBIAN_FRONTEND=noninteractive apt-get install -y git
    fi
    ;;
  *) die "unsupported OS; dots supports ubuntu and macos" 3 ;;
esac

if [ -d "$DOTS_DIR/.git" ]; then
  say "using the existing repo at $DOTS_DIR"
elif [ -e "$DOTS_DIR" ]; then
  die "$DOTS_DIR exists and is not a git repo; move it or set DOTS_DIR"
else
  say "cloning $DOTS_REPO to $DOTS_DIR"
  git clone "$DOTS_REPO" "$DOTS_DIR"
fi

exec "$DOTS_DIR/bin/dots" install "$@"
