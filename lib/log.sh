#!/usr/bin/env bash
# Logger. Messages go to stderr (stdout is kept for data such as versions and
# the report) and, when DOTS_LOG_FILE is set, to the run's log file with full
# verbose detail. Values of secret keys are masked everywhere.

# _dots_replace OUT TEXT FIND REPL: literal replace-all into variable OUT.
# Written as a loop because bash 3.2 keeps the quotes in ${x//p/"$r"}.
_dots_replace() {
  # Locals carry a unique prefix: bash scoping is dynamic, so a local with the
  # caller's variable name would swallow the printf -v below.
  local __dr_out=$1 __dr_text=$2 __dr_find=$3 __dr_repl=$4 __dr_res=''
  if [ -n "$__dr_find" ]; then
    while [[ $__dr_text == *"$__dr_find"* ]]; do
      __dr_res+=${__dr_text%%"$__dr_find"*}$__dr_repl
      __dr_text=${__dr_text#*"$__dr_find"}
    done
  fi
  printf -v "$__dr_out" '%s' "$__dr_res$__dr_text"
}

# dots_is_secret_key KEY: true for keys whose values must never be shown.
dots_is_secret_key() {
  case $1 in *_TOKEN | *_KEY | *_SECRET | *_PASSWORD) return 0 ;; esac
  return 1
}

# dots_mask TEXT: prints TEXT with the value of every exported secret key
# replaced by ***.
dots_mask() {
  local masked=$1 name val
  for name in $(compgen -e); do
    dots_is_secret_key "$name" || continue
    val=${!name-}
    [ -n "$val" ] || continue
    _dots_replace masked "$masked" "$val" '***'
  done
  printf '%s' "$masked"
}

_dots_color() {
  if [ -t 2 ] && [ -z "${NO_COLOR:-}" ]; then printf '\033[%sm' "$1"; fi
}

# _dots_log LEVEL MESSAGE
_dots_log() {
  local level=$1 msg prefix='' color=''
  msg=$(dots_mask "$2")
  if [ -n "${DOTS_APP:-}" ]; then prefix="[$DOTS_APP] "; fi
  if [ -n "${DOTS_LOG_FILE:-}" ]; then
    printf '%s %-5s %s%s\n' "$(date '+%H:%M:%S')" "$level" "$prefix" "$msg" >>"$DOTS_LOG_FILE" 2>/dev/null || true
  fi
  case $level in
    debug) [ "${DOTS_VERBOSE:-false}" = true ] || return 0; color='2' ;;
    info) color='1;34' ;;
    ok) color='1;32' ;;
    warn) color='1;33' ;;
    error) color='1;31' ;;
  esac
  case $level in
    info) msg="==> $prefix$msg" ;;
    ok) msg="  ✓ $prefix$msg" ;;
    warn) msg="  ! $prefix$msg" ;;
    error) msg="  ✗ $prefix$msg" ;;
    debug) msg="    $prefix$msg" ;;
  esac
  printf '%s%s%s\n' "$(_dots_color "$color")" "$msg" "$(_dots_color 0)" >&2
}

log_info() { _dots_log info "$*"; }
log_ok() { _dots_log ok "$*"; }
log_warn() { _dots_log warn "$*"; }
log_debug() { _dots_log debug "$*"; }

# log_error also records the message as the app's last error, which the
# report shows as the failure detail.
log_error() {
  _dots_log error "$*"
  if [ -n "${DOTS_ERROR_FILE:-}" ]; then
    dots_mask "$*" >"$DOTS_ERROR_FILE" 2>/dev/null || true
  fi
}
