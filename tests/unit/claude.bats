#!/usr/bin/env bats

setup() {
  load helpers
  setup_dots
  command -v jq >/dev/null || skip "requires jq"
  cp "$DOTS_REPO/apps/claude.sh" "$DOTS_ROOT/apps/"
  cp -R "$DOTS_REPO/configs/claude" "$DOTS_ROOT/configs/"
  settings="$HOME/.claude/settings.json"
  defaults="$DOTS_ROOT/configs/claude/.claude/settings.json"
  mkdir -p "$HOME/.claude"
}

@test "Claude migrates a symlink once and keeps status line links" {
  ln -s "$defaults" "$settings"
  DOTS_DRY_RUN=true runner claude configure
  [ -L "$settings" ]
  runner claude configure
  [ ! -L "$settings" ]
  [ -L "$HOME/.claude/statusline.conf" ]
  cmp "$defaults" "$settings"
  reset_changes
  runner claude configure
  [ "$(changes)" = 0 ]
  [ "$(runner claude _configstatus)" = linked ]
}

@test "Claude update restores preferences while retaining local hooks and permission settings" {
  runner claude configure
  cat >"$settings" <<'JSON'
{"theme":"light","skipDangerousModePermissionPrompt":true,"permissions":{"deny":["Read(secret)"]},
 "hooks":{"Stop":[{}],"PreToolUse":[{"matcher":"Bash","hooks":[{"command":"rtk hook claude"},{"command":"local"}]}]}}
JSON
  [ "$(runner claude _configstatus)" = drift ]
  mkdir -p "$HOME/.local/bin"
  printf '#!/bin/sh\nexit 0\n' >"$HOME/.local/bin/claude"
  chmod +x "$HOME/.local/bin/claude"
  runner claude update
  jq -e '.theme == "auto" and .skipDangerousModePermissionPrompt and
    (.permissions.deny | index("Read(secret)") != null) and .hooks.Stop == [{}] and
    [.hooks.PreToolUse[].hooks[].command] == ["rtk hook claude","local"]' "$settings"
  [ "$(runner claude _configstatus)" = linked ]
  runner claude delete
  [ -f "$settings" ]
}

@test "Claude refuses to overwrite malformed settings" {
  echo '{' >"$settings"
  run runner claude configure
  [ "$status" -ne 0 ]
  [ "$(cat "$settings")" = '{' ]
}
