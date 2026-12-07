#!/usr/bin/env bash
# Claude Code (native build), with ~/.claude/settings.json and the status line
# script. The binary is checked against the SHA256 that Anthropic publishes in
# each release's manifest, then `claude install` sets up ~/.local/bin/claude.
# Claude Code updates itself; `dots update` runs `claude update`.
# The settings call the rtk hook, so rtk comes first; the status line needs
# jq, which core installs.
# shellcheck disable=SC2034  # app data, read by the engine
DEPENDS=(core rtk)

CLAUDE_RELEASES="https://downloads.claude.ai/claude-code-releases"
CLAUDE_BIN="$HOME/.local/bin/claude"

_claude_platform() {
  local os arch
  case $DOTS_OS in
    macos) os=darwin ;;
    *) os=linux ;;
  esac
  case $DOTS_ARCH in
    x86_64 | amd64) arch=x64 ;;
    arm64 | aarch64) arch=arm64 ;;
    *)
      log_error "Claude Code has no build for $DOTS_ARCH"
      return 1
      ;;
  esac
  printf '%s-%s' "$os" "$arch"
}

app_status() {
  [ -x "$CLAUDE_BIN" ] || return 1
  "$CLAUDE_BIN" --version 2>/dev/null | awk 'NR == 1 {print $1}'
}

app_install() {
  local platform version manifest checksum tmpd re
  platform=$(_claude_platform)
  version=$(curl -fsSL "$CLAUDE_RELEASES/latest") || version=''
  re='^[0-9]+\.[0-9]+\.[0-9]+'
  if ! [[ $version =~ $re ]]; then
    log_error "cannot read the latest Claude Code version from $CLAUDE_RELEASES"
    return 1
  fi
  manifest=$(curl -fsSL "$CLAUDE_RELEASES/$version/manifest.json" | tr -d '\n') || manifest=''
  re="\"$platform\"[[:space:]]*:[[:space:]]*[{][^{}]*\"checksum\"[[:space:]]*:[[:space:]]*\"([a-f0-9]{64})\""
  if ! [[ $manifest =~ $re ]]; then
    log_error "no checksum for $platform in the Claude Code $version manifest"
    return 1
  fi
  checksum=${BASH_REMATCH[1]}
  tmpd=$(mktemp -d "${TMPDIR:-/tmp}/dots-claude.XXXXXX")
  dots_fetch "$CLAUDE_RELEASES/$version/$platform/claude" "$tmpd/claude" "$checksum" || {
    rm -rf "$tmpd"
    return 1
  }
  run chmod +x "$tmpd/claude"
  run bash -c 'cd "$1" && ./claude install' _ "$tmpd"
  rm -rf "$tmpd"
}

app_update() { run "$CLAUDE_BIN" update; }

app_delete() {
  dots_unlink_app "$DOTS_APP"
  if [ -e "$CLAUDE_BIN" ] || [ -L "$CLAUDE_BIN" ]; then run rm -f "$CLAUDE_BIN"; fi
  if [ -d "$HOME/.local/share/claude" ]; then run rm -rf "$HOME/.local/share/claude"; fi
}
