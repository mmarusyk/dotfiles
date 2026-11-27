# Shared setup: every test gets its own DOTS_ROOT, HOME and state folder.

setup_dots() {
  DOTS_REPO="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  export DOTS_REPO
  export DOTS_LIB="$DOTS_REPO/lib"
  export DOTS_ROOT="$BATS_TEST_TMPDIR/root"
  export HOME="$BATS_TEST_TMPDIR/home"
  export DOTS_STATE="$HOME/.local/state/dots"
  export DOTS_RUN_DIR="$BATS_TEST_TMPDIR/run"
  export DOTS_OS=ubuntu DOTS_DRY_RUN=false DOTS_YES=true DOTS_VERBOSE=false DOTS_RUN_ID=run1
  export DOTS_CHANGES_FILE="$DOTS_RUN_DIR/changes"
  unset DOTS_NAME DOTS_EMAIL DOTS_LOG_FILE
  mkdir -p "$DOTS_ROOT/apps" "$DOTS_ROOT/configs" "$HOME" "$DOTS_RUN_DIR"
  : >"$DOTS_CHANGES_FILE"
}

# dots_sh CODE: runs CODE in a fresh bash with the engine libraries loaded,
# like the engine does (bats' own `run` stays untouched).
dots_sh() {
  bash -c 'set -euo pipefail
    for m in log os run env resolve deps pkg link guard report phases; do . "$DOTS_LIB/$m.sh"; done
    '"$1"
}

# runner APP CMD: one app command in a fresh process, as the engine runs it.
runner() {
  bash "$DOTS_LIB/runner.sh" "$@"
}

# changes: number of side effects recorded since the last reset.
changes() {
  wc -l <"$DOTS_CHANGES_FILE" | tr -d ' '
}

reset_changes() {
  : >"$DOTS_CHANGES_FILE"
}

# app NAME [BODY]: writes apps/NAME.sh.
app() {
  printf '%s\n' "${2:-}" >"$DOTS_ROOT/apps/$1.sh"
}
