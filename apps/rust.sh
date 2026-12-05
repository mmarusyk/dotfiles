#!/usr/bin/env bash
# Rust on the stable channel, managed by mise (which sets up rustup in
# ~/.rustup and ~/.cargo). pkg-config, and openssl@3 on macOS, let crates
# that link C libraries build. On Ubuntu the linker and the OpenSSL headers
# come from core (build-essential, libssl-dev); on macOS the linker comes
# from the Xcode command-line tools that bootstrap installs, and the OpenSSL
# headers from openssl@3. Delete drops rust from the global mise config and
# keeps the rest: pkg-config and openssl@3 are shared with everything else mise
# compiles, and ~/.rustup may hold a toolchain the user had before.
# shellcheck disable=SC2034  # app data, read by the engine
DEPENDS=(mise)
MISE="rust@stable"
APT="pkg-config"
BREW="pkg-config openssl@3"

# _rust_x CMD...: runs CMD with the global toolchain. mise starts in $HOME, so
# a project's mise.toml or rust-toolchain.toml in the current folder can
# neither pick another toolchain nor make mise install its tools.
_rust_x() { mise -C "$HOME" x -- "$@"; }

# Status: every package installed; prints the toolchain version. mise may
# list the channel name instead of a number, so rustc answers then.
app_status() {
  local ver
  dots_next || return 1
  ver=$(_dots_item_version mise:rust) || ver=''
  case $ver in
    [0-9]*) ;;
    *) ver=$(_rust_x rustc --version 2>/dev/null | awk 'NR == 1 {print $2}') || ver='' ;;
  esac
  printf '%s\n' "$ver"
}

# Update: the default upgrades pkg-config and openssl@3; a channel never shows
# in `mise outdated`, so rustup checks and updates the stable toolchain. Only
# "up to date" for stable skips it (rustup has printed it in both cases); an
# answer that reads differently runs the update, so a release is not missed.
# No answer at all (offline, say) skips it with a warning. The exit code of
# `rustup check` is not used: some versions exit non-zero when an update exists.
app_update() {
  local out
  dots_next
  out=$(_rust_x rustup check 2>/dev/null) || true
  if [ -z "$out" ]; then
    log_warn "rust: rustup check gave no answer; toolchain not updated"
    return 0
  fi
  if printf '%s\n' "$out" | grep -i '^stable-.* - up to date' >/dev/null; then
    return 0
  fi
  run mise -C "$HOME" x -- rustup update stable --no-self-update
}

# Delete: removes rust from the global mise config. --no-prune keeps the
# toolchain: mise would otherwise uninstall stable from ~/.rustup, which may be
# the user's own.
app_delete() {
  dots_unlink_app "$DOTS_APP"
  if _dots_mise_installed rust; then
    run mise unuse -g --yes --no-prune rust
  fi
}
