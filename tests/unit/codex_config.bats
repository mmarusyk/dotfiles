#!/usr/bin/env bats

setup() {
  load helpers
  setup_dots
  python3 -I -c 'import tomllib' 2>/dev/null || skip 'requires Python 3.11+'
  unset CODEX_HOME
  cp -R "$DOTS_REPO/apps/codex.sh" "$DOTS_REPO/apps/codex" "$DOTS_ROOT/apps/"
  cp -R "$DOTS_REPO/configs/codex" "$DOTS_ROOT/configs/"
  settings="$HOME/.codex/config.toml"
  defaults="$DOTS_ROOT/configs/codex/.codex/config.toml"
}

@test "Codex creates private settings once and detects drift without writing" {
  [ "$(runner codex _configstatus)" = missing ]
  DOTS_DRY_RUN=true runner codex configure
  [ ! -e "$settings" ]
  runner codex configure
  [ ! -L "$settings" ]
  cmp "$defaults" "$settings"
  [ "$(find "$settings" -perm 600)" = "$settings" ]
  reset_changes
  runner codex configure
  [ "$(changes)" = 0 ]
  echo 'model_reasoning_effort = "low"' >"$settings"
  [ "$(runner codex _configstatus)" = drift ]
  grep -F '"low"' "$settings"
}

@test "Codex update preserves local preferences, comments, trust and hook state" {
  export CODEX_HOME="$HOME/custom home" CODEX_INSTALL_DIR="$HOME/bin"
  mkdir -p "$CODEX_HOME" "$CODEX_INSTALL_DIR"
  printf '#!/bin/sh\n[ "$1" = update ]\n' >"$CODEX_INSTALL_DIR/codex"
  chmod +x "$CODEX_INSTALL_DIR/codex"
  local config="$CODEX_HOME/config.toml"
  cat >"$config" <<'TOML'
model = "local"
model_reasoning_effort = "low" # local comment
[projects."/example"]
trust_level = "trusted"
[hooks.state."orca"]
enabled = true
trusted_hash = "preserve"
[profiles.work]
model_reasoning_effort = "medium"
TOML
  sed 's/"low"/"high"/' "$config" >"$HOME/expected"
  runner codex update
  cmp "$config" "$HOME/expected"
  [ "$(runner codex _configstatus)" = linked ]
  [ ! -e "$settings" ]
  runner codex delete
  cmp "$config" "$HOME/expected"
}

@test "Codex inserts missing shared preferences before local tables" {
  mkdir -p "$HOME/.codex"
  printf '%s\n' '[profiles.work]' 'model_reasoning_effort = "low"' >"$settings"
  cat "$defaults" "$settings" >"$HOME/expected"
  runner codex configure
  cmp "$settings" "$HOME/expected"
}

@test "Codex refuses malformed TOML and unrelated symlinks" {
  mkdir -p "$HOME/.codex"
  echo '[broken' >"$settings"
  run runner codex configure
  [ "$status" -ne 0 ]
  [ "$(cat "$settings")" = '[broken' ]
  mv "$settings" "$HOME/other"
  ln -s "$HOME/other" "$settings"
  run runner codex configure
  [ "$status" -ne 0 ]
  [ -L "$settings" ]
  [ "$(cat "$HOME/other")" = '[broken' ]
}

@test "Codex replaces a dotfiles symlink without writing through it" {
  mkdir -p "$HOME/.codex"
  ln -s "$defaults" "$settings"
  runner codex configure
  [ ! -L "$settings" ]
  cmp "$defaults" "$settings"
}
