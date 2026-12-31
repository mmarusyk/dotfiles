#!/usr/bin/env bash
# Runs one app command in a fresh bash process:
#   bash lib/runner.sh APP COMMAND
# A fresh process keeps apps isolated and keeps `set -e` working (bash ignores
# it inside functions called from `if`). COMMAND is bootstrap, install,
# update, delete, configure or status, or one of the engine's own queries:
#   _info          metadata: deps, protected, configure_as_dep, supported,
#                  contract
#   _configstatus  linked, drift, missing, stale or none
# The engine exports DOTS_ROOT, DOTS_OS and the other DOTS_* variables.

set -euo pipefail

DOTS_LIB=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
for _dots_m in log run env resolve pkg link; do
  # shellcheck source=/dev/null
  . "$DOTS_LIB/$_dots_m.sh"
done
unset _dots_m

DOTS_APP=$1
DOTS_CMD=$2
# shellcheck disable=SC2034  # read by lib/run.sh and lib/resolve.sh
DOTS_IN_RUNNER=1 DOTS_LEVEL=0
export DOTS_APP

dots_env_load

# dots_app_info: what the engine needs to know about the app on this OS.
dots_app_info() {
  local supported=no contract=no deps=''
  if [ -n "${DEPENDS[*]+set}" ]; then deps="${DEPENDS[*]}"; fi
  printf 'deps=%s\nprotected=%s\nconfigure_as_dep=%s\n' "$deps" "${PROTECTED:-false}" "${CONFIGURE_AS_DEPENDENCY:-true}"
  if dots_has_pkg_data; then
    supported=yes
  else
    dots_resolve_cmd "$DOTS_APP" install 1
    if [ "$DOTS_RES_LEVEL" -lt 4 ]; then supported=yes; fi
  fi
  if [ -n "${APT:-}${BREW:-}${CASK:-}${SNAP:-}${MISE:-}" ]; then
    contract=yes
  else
    dots_resolve_cmd "$DOTS_APP" status 1
    if [ "$DOTS_RES_LEVEL" -lt 4 ]; then contract=yes; fi
  fi
  printf 'supported=%s\ncontract=%s\n' "$supported" "$contract"
}

# App data comes only from the app file, never from the environment (snapd,
# for one, exports SNAP to everything started from a snap).
unset DEPENDS PROTECTED CONFIGURE_AS_DEPENDENCY APT SNAP SNAP_CLASSIC BREW CASK MISE APT_KEY APT_REPO BREW_TAP COPY MERGE
if [ -f "$DOTS_ROOT/apps/$DOTS_APP.sh" ]; then
  # shellcheck source=/dev/null
  . "$DOTS_ROOT/apps/$DOTS_APP.sh"
fi

case $DOTS_CMD in
  _info) dots_app_info ;;
  _configstatus) dots_config_status "$DOTS_APP" ;;
  bootstrap | install | update | delete | configure | status) _dots_dispatch 1 ;;
  *)
    log_error "unknown app command: $DOTS_CMD"
    exit 2
    ;;
esac
