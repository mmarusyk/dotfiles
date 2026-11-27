#!/usr/bin/env bash
# Root check, lock, sudo keepalive and traps.

dots_guard_root() {
  if [ "$(id -u)" = 0 ]; then
    log_error "do not run dots as root; it asks for sudo when it needs it"
    exit 3
  fi
}

# dots_lock: one run at a time. The lock folder holds the PID; a lock whose
# process has died is cleared.
dots_lock() {
  local lock="$DOTS_STATE/lock" pid
  mkdir -p "$DOTS_STATE"
  if ! mkdir "$lock" 2>/dev/null; then
    pid=$(cat "$lock/pid" 2>/dev/null || true)
    if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
      log_error "another dots run (PID $pid) holds $lock"
      exit 3
    fi
    log_warn "clearing a stale lock left by PID ${pid:-unknown}"
    rm -rf "$lock"
    if ! mkdir "$lock" 2>/dev/null; then
      log_error "cannot take the lock at $lock"
      exit 3
    fi
  fi
  printf '%s\n' "$$" >"$lock/pid"
  DOTS_LOCKED=true
}

dots_unlock() {
  if [ "${DOTS_LOCKED:-false}" = true ]; then
    rm -rf "$DOTS_STATE/lock"
    DOTS_LOCKED=false
  fi
}

# dots_sudo_start: asks for sudo once and keeps it alive until dots exits.
dots_sudo_start() {
  if ! has sudo; then
    log_error "sudo is required but not installed"
    exit 3
  fi
  # -v refreshes the credentials without running a command: sudo-rs runs a
  # command in a pty and puts the terminal in raw mode meanwhile, which breaks
  # the line endings of anything dots prints at that moment.
  if ! sudo -n -v </dev/null 2>/dev/null; then
    if [ ! -t 0 ]; then
      log_error "sudo needs a password and there is no terminal to ask on"
      exit 3
    fi
    log_info "dots needs sudo for package changes"
    if ! sudo -v; then
      log_error "sudo failed"
      exit 3
    fi
  fi
  (
    while kill -0 "$$" 2>/dev/null; do
      sudo -n -v </dev/null || exit 0
      sleep 50
    done
  ) >/dev/null 2>&1 &
  DOTS_SUDO_PID=$!
}

_dots_on_exit() {
  local rc=$?
  if [ -n "${DOTS_SUDO_PID:-}" ]; then kill "$DOTS_SUDO_PID" 2>/dev/null || true; fi
  if [ "${DOTS_REPORT_READY:-false}" = true ] && [ "${DOTS_REPORT_DONE:-false}" != true ]; then
    dots_report_print || true
  fi
  dots_unlock
  if [ -n "${DOTS_RUN_DIR:-}" ]; then rm -rf "$DOTS_RUN_DIR"; fi
  exit "$rc"
}

dots_traps() {
  trap _dots_on_exit EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
}
