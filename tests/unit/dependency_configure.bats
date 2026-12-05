#!/usr/bin/env bats
# An app added only as a dependency is not configured when it opts out
# (CONFIGURE_AS_DEPENDENCY=false); named apps are configured as before.

setup() {
  load helpers
  setup_dots
  export DOTS_COMMAND=install
  # "base" opts out; "one" and "two" need it; "plain" does not opt out.
  app base 'CONFIGURE_AS_DEPENDENCY=false
app_status() { if [ -f "$HOME/base-installed" ]; then echo 1.0; else return 1; fi; }
app_install() { run touch "$HOME/base-installed"; }
app_configure() { run bash -c "echo generated >\"\$HOME/base-config\""; }'
  app one 'DEPENDS=(base)
app_status() { if [ -f "$HOME/one-installed" ]; then echo 1.0; else return 1; fi; }
app_install() { run touch "$HOME/one-installed"; }'
  app two 'DEPENDS=(base)
app_status() { return 1; }'
  app plain 'app_status() { echo 1.0; }
app_configure() { run bash -c "echo placed >\"\$HOME/plain-config\""; }'
  app needs_plain 'DEPENDS=(plain)
app_status() { echo 1.0; }'
}

# configure_run TARGETS...: expand, sort, configure each, print base's detail.
configure_run() {
  dots_sh 'DOTS_TARGETS=('"$*"'); DOTS_CLI_APPS=("${DOTS_TARGETS[@]}"); dots_expand_deps 2>/dev/null; dots_sort
    for a in "${DOTS_ORDER[@]}"; do _dots_configure_one "$a" 2>/dev/null; done
    printf "%s" "$(dots_detail_get base)"'
}

@test "a hand-written config of an opted-out dependency is left alone" {
  echo mine >"$HOME/base-config"
  run configure_run one
  [ "$status" -eq 0 ]
  [ "$(cat "$HOME/base-config")" = mine ]
}

@test "the config of an opted-out dependency is not created" {
  run configure_run one
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/base-config" ]
}

@test "an opted-out dependency still takes part in verify" {
  run dots_sh 'DOTS_TARGETS=(one); DOTS_CLI_APPS=(one); dots_expand_deps 2>/dev/null; dots_sort
    _dots_configure_one base 2>/dev/null
    if dots_is_done base; then echo done; else echo active; fi'
  [ "$output" = active ]
}

@test "a dependency that is missing is installed before the app that needs it" {
  run dots_sh 'DOTS_TARGETS=(one); DOTS_CLI_APPS=(one); dots_expand_deps 2>/dev/null; dots_sort
    echo "${DOTS_ORDER[*]}"
    for a in "${DOTS_ORDER[@]}"; do _dots_install_one "$a" 2>/dev/null; done
    if [ -f "$HOME/base-installed" ] && [ -f "$HOME/one-installed" ]; then echo both; fi'
  [ "${lines[0]}" = "base one" ]
  [ "${lines[1]}" = both ]
}

@test "the report says configure was skipped and names every app that needs it" {
  run configure_run one two
  [ "$output" = "configure skipped: needed by one, two" ]
}

@test "an opted-out app named by the owner is configured as before" {
  run configure_run base one
  [ "$status" -eq 0 ]
  [ "$(cat "$HOME/base-config")" = generated ]
}

@test "a dependency that does not opt out is configured as before" {
  run configure_run needs_plain
  [ "$status" -eq 0 ]
  [ "$(cat "$HOME/plain-config")" = placed ]
}

# verify_run MODE TARGETS...: expand, sort, run the final check; print base's
# result and detail. The check's warnings go to $BATS_TEST_TMPDIR/err.
verify_run() {
  local mode=$1
  shift
  DOTS_COMMAND=$mode dots_sh 'DOTS_TARGETS=('"$*"'); DOTS_CLI_APPS=("${DOTS_TARGETS[@]}"); dots_expand_deps 2>/dev/null; dots_sort
    dots_phase_verify '"$mode"' 2>"$BATS_TEST_TMPDIR/err"
    printf "%s|%s" "$(dots_result_get base)" "$(dots_detail_get base)"'
}

# base has a config file that was never linked, so its config state is missing.
base_with_missing_config() {
  mkdir -p "$DOTS_ROOT/configs/base"
  echo conf >"$DOTS_ROOT/configs/base/.baseconf"
}

@test "verify says nothing about the configs of a skipped dependency after install" {
  base_with_missing_config
  touch "$HOME/base-installed"
  run verify_run install one
  [ "$output" = "ok|" ]
  ! grep -q "configs are" "$BATS_TEST_TMPDIR/err"
}

@test "verify says nothing about the configs of a skipped dependency after update" {
  base_with_missing_config
  touch "$HOME/base-installed"
  run verify_run update one
  [ "$output" = "ok|" ]
  ! grep -q "configs are" "$BATS_TEST_TMPDIR/err"
}

@test "verify says nothing about the configs of a skipped dependency after configure" {
  base_with_missing_config
  touch "$HOME/base-installed"
  run verify_run configure one
  [ "$output" = "ok|" ]
  ! grep -q "configs are" "$BATS_TEST_TMPDIR/err"
}

@test "verify still warns about the configs of an opted-out app that was named" {
  base_with_missing_config
  touch "$HOME/base-installed"
  run verify_run install base one
  [ "$output" = "ok|configs: missing" ]
  grep -q "base configs are missing" "$BATS_TEST_TMPDIR/err"
}

@test "verify fails a skipped dependency that is not installed" {
  base_with_missing_config
  run verify_run install one
  [ "$output" = "failed|verify: not installed" ]
}
