#!/usr/bin/env bats
# The update step's report detail: up to date, or updated from one version to another.

setup() {
  load helpers
  setup_dots
  export DOTS_COMMAND=update
  echo 1.0 >"$HOME/ver"
  app demo 'app_status() { cat "$HOME/ver"; }
app_update() { if [ -n "${NEW:-}" ]; then run bash -c "echo $NEW >\"\$HOME/ver\""; fi; }'
}

update_detail() {
  dots_sh '_dots_update_one demo; printf "%s|%s" "$(dots_result_get demo)" "$(dots_detail_get demo)"' 2>/dev/null
}

@test "an app with nothing to update is up to date, with its version" {
  run update_detail
  [ "$output" = "ok|up to date (1.0)" ]
}

@test "an update reports the version it came from and the one it went to" {
  NEW=1.1 run update_detail
  [ "$output" = "changed|updated from 1.0 to 1.1" ]
}

@test "a change that keeps the version reports only the version" {
  NEW=1.0 run update_detail
  [ "$output" = "changed|updated to 1.0" ]
}
