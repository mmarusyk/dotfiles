#!/usr/bin/env bash
# Claude Code (native build), with ~/.claude/settings.json and the status line
# script. The binary is checked against the SHA256 that Anthropic publishes in
# each release's manifest, then `claude install` sets up ~/.local/bin/claude.
# Claude Code updates itself; `dots update` runs `claude update`.
# The settings call the rtk hook, so rtk comes first; the status line needs
# jq, which core installs.
# shellcheck disable=SC2034  # app data, read by the engine
DEPENDS=(core rtk)
MERGE=(.claude/settings.json)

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

app_delete() {
  dots_unlink_app "$DOTS_APP"
  if [ -e "$CLAUDE_BIN" ] || [ -L "$CLAUDE_BIN" ]; then run rm -f "$CLAUDE_BIN"; fi
  if [ -d "$HOME/.local/share/claude" ]; then run rm -rf "$HOME/.local/share/claude"; fi
}

# Preserve local integrations and acknowledgements. Keep local deny rules too.
_claude_merge_json() {
  jq -se --arg mode "${3:-write}" '
    if length != 2 or any(.[]; type != "object") then error("expected two settings objects") else . end
    | .[0] as $base | .[1] as $local
    | ($local * $base)
    | .permissions.deny = (reduce ($local.permissions.deny // [])[] as $rule
        (.permissions.deny; if index($rule) then . else . + [$rule] end))
    | .hooks.PreToolUse = ($base.hooks.PreToolUse + [
        ($local.hooks.PreToolUse // [])[]
        | if .matcher == "Bash" then
            .hooks |= map(select(.command != "rtk hook claude"))
            | select(.hooks != [])
          else . end
      ])
    | if $mode == "check" then . == $local else . end
  ' "$1" "$2"
}

# Replace the old dots symlink atomically. Never write through it into Git.
_claude_write_settings() (
  local src=$1 dest=$2 input=$3 tmp
  mkdir -p "$(dirname "$dest")" || exit 1
  tmp=$(mktemp "$dest.XXXXXX") || exit 1
  trap 'rm -f "$tmp"' EXIT
  _claude_merge_json "$src" "$input" >"$tmp" || exit 1
  mv -f "$tmp" "$dest"
)

app_merge_config() {
  local src=$1 dest=$2 action=$3 input=$2
  if [ -L "$dest" ] && [ "$(readlink "$dest")" != "$src" ]; then
    log_error "unexpected symlink at $dest"
    return 1
  fi
  if [ ! -e "$dest" ]; then
    input=/dev/stdin
  elif [ ! -f "$dest" ]; then
    log_error "expected a file at $dest"
    return 1
  elif [ ! -L "$dest" ] && _claude_merge_json "$src" "$dest" check >/dev/null; then
    return 0
  fi
  [ "$action" = apply ] || return 1
  run _claude_write_settings "$src" "$dest" "$input" <<< '{}' || return 1
  dots_detail "merged Claude settings"
}

app_update() {
  run "$CLAUDE_BIN" update
  app_merge_config "$DOTS_ROOT/configs/claude/${MERGE[0]}" "$HOME/${MERGE[0]}" apply
}
