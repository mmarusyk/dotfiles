#!/usr/bin/env bats
# Claude Code status line script: segments from the session JSON, the
# statusline.conf layout, and today's cost summed across sessions.

setup() {
  load helpers
  setup_dots
  if ! command -v jq >/dev/null 2>&1; then skip "needs jq"; fi
  SCRIPT="$DOTS_REPO/configs/claude/.claude/statusline-command.sh"
  export XDG_STATE_HOME="$BATS_TEST_TMPDIR/state"
  export CLAUDE_STATUSLINE_CONF="$BATS_TEST_TMPDIR/statusline.conf"
  : >"$CLAUDE_STATUSLINE_CONF"
  # Plain text, so the assertions don't need to match color codes.
  export NO_COLOR=1
}

# session ID COST [EXTRA_JSON]: runs the script on a minimal session JSON.
session() {
  local json
  json=$(printf '{"session_id":"%s","model":{"display_name":"Opus 5.5"},"cost":{"total_cost_usd":%s,"total_duration_ms":3725000},"context_window":{"used_percentage":42.4,"context_window_size":1000000},"workspace":{"current_dir":"%s"}%s}' \
    "$1" "$2" "$BATS_TEST_TMPDIR" "${3:-}")
  printf '%s' "$json" | bash "$SCRIPT"
}

@test "default line shows model, context, size, costs and elapsed" {
  run session s1 1.5
  [ "$status" -eq 0 ]
  [[ $output == "Opus 5.5  ████░░░░░░ 42%  1M ctx  \$1.50  \$1.50 today  1:02:05  "* ]] || false
}

@test "optional segments show only when enabled" {
  run session s1 1 ',"effort":{"level":"high"},"thinking":{"enabled":true},"fast_mode":true,"output_style":{"name":"Explanatory"},"agent":{"name":"reviewer"}'
  [[ $output == "Opus 5.5  effort:high  thinking  fast  style:Explanatory  agent:reviewer  "* ]] || false
  run session s1 1 ',"thinking":{"enabled":false},"fast_mode":false,"output_style":{"name":"default"}'
  [[ $output == "Opus 5.5  ████"* ]] || false
}

@test "statusline.conf picks segments and rows" {
  printf '%s\n' 'STATUSLINE_LINES=("model cost" "folder")' 'STATUSLINE_SEP=" | "' >>"$CLAUDE_STATUSLINE_CONF"
  run session s1 2
  [ "${lines[0]}" = "Opus 5.5 | \$2.00" ]
  [ "${lines[1]}" = "${BATS_TEST_TMPDIR##*/}" ]
}

@test "custom segments and colors from statusline.conf" {
  printf '%s\n' 'seg_hello() { SEG=hi; }' 'COLOR_hello=31' 'STATUSLINE_LINES=("hello")' >>"$CLAUDE_STATUSLINE_CONF"
  unset NO_COLOR
  run session s1 2
  [ "$output" = $'\033[31mhi\033[0m' ]
}

@test "today sums sessions, keeps the latest cost and survives a reset" {
  session a 1 >/dev/null
  session a 2.5 >/dev/null
  run session b 1
  [[ $output == *'$3.50 today'* ]] || false
  # Session a's cost drops (reset): what it had counted stays.
  run session a 0.5
  [[ $output == *'$4.00 today'* ]] || false
}

@test "a session running past midnight counts only today's share" {
  mkdir -p "$XDG_STATE_HOME/claude-statusline"
  echo "2000-01-01 0 0 3.000000" >"$XDG_STATE_HOME/claude-statusline/old"
  run session old 5
  [[ $output == *'$5.00  $2.00 today'* ]] || false
}

@test "no jq data still prints a line" {
  run bash -c 'printf "not json" | bash "$1"' _ "$SCRIPT"
  [ "$status" -eq 0 ]
  [[ $output == "unknown  ░░░░░░░░░░ --%"* ]] || false
}
