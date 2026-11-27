#!/usr/bin/env bash
# Side-effect helpers: run, dots_fetch, dots_run_script, confirm, has,
# dots_require, dots_detail.

# _dots_record_change LINE: notes that this app changed something, so the
# report shows "changed" instead of "ok".
_dots_record_change() {
  if [ -n "${DOTS_CHANGES_FILE:-}" ]; then
    printf '%s\n' "$1" >>"$DOTS_CHANGES_FILE"
  fi
}

# run CMD...: every side effect goes through here. Dry-run prints the command
# instead; verbose prints it before running. Secrets are masked in both.
# For pipes or redirection use: run bash -c '...' _ args
run() {
  local line
  line=$(dots_mask "$*")
  _dots_record_change "$line"
  if [ "${DOTS_DRY_RUN:-false}" = true ]; then
    _dots_log info "[dry-run] $line"
    return 0
  fi
  log_debug "+ $line"
  "$@"
}

has() { command -v "$1" >/dev/null 2>&1; }

# dots_require CMD...: fails the app with a clear message if a command is missing.
dots_require() {
  local cmd missing=''
  for cmd in "$@"; do
    has "$cmd" || missing+=" $cmd"
  done
  if [ -n "$missing" ]; then
    log_error "${DOTS_APP:-dots} needs:$missing (not found on PATH)"
    return 1
  fi
}

# dots_detail TEXT: adds TEXT to this app's row in the report.
dots_detail() {
  if [ -n "${DOTS_DETAIL_FILE:-}" ]; then
    printf '%s\n' "$*" >>"$DOTS_DETAIL_FILE"
  fi
}

dots_sha256() {
  if has sha256sum; then
    sha256sum "$1" | cut -d' ' -f1
  else
    shasum -a 256 "$1" | cut -d' ' -f1
  fi
}

# _dots_download URL DEST: read-only download, also used by dry-run checks.
_dots_download() {
  curl -fsSL --retry 3 -o "$2" "$1"
}

# _dots_check_sha FILE SHA256
_dots_check_sha() {
  local actual
  actual=$(dots_sha256 "$1")
  if [ "$actual" != "$2" ]; then
    log_error "checksum mismatch for $1: expected $2, got $actual"
    return 1
  fi
}

# dots_fetch URL DEST [SHA256]: downloads to a temp file, checks the checksum
# when given, then moves it into place.
dots_fetch() {
  local url=$1 dest=$2 sha=${3:-} tmp
  if [ "${DOTS_DRY_RUN:-false}" = true ]; then
    run curl -fsSL -o "$dest" "$url"
    return 0
  fi
  tmp=$(mktemp "${TMPDIR:-/tmp}/dots-fetch.XXXXXX")
  log_debug "+ curl -fsSL -o $tmp $url"
  if ! _dots_download "$url" "$tmp"; then
    rm -f "$tmp"
    log_error "download failed: $url"
    return 1
  fi
  if [ -n "$sha" ] && ! _dots_check_sha "$tmp" "$sha"; then
    rm -f "$tmp"
    return 1
  fi
  run mkdir -p "$(dirname "$dest")"
  run mv "$tmp" "$dest"
}

# dots_run_script URL SHA256 -- ARGS...: downloads a script, checks its
# checksum, then runs it with bash. Never pipes a download into a shell.
dots_run_script() {
  local url=$1 sha=$2 tmp rc=0
  shift 2
  if [ "${1:-}" = -- ]; then shift; fi
  if [ -z "$sha" ]; then
    log_error "dots_run_script needs a pinned SHA256 for $url"
    return 1
  fi
  if [ "${DOTS_DRY_RUN:-false}" = true ]; then
    run bash "$url" "$@"
    return 0
  fi
  tmp=$(mktemp "${TMPDIR:-/tmp}/dots-script.XXXXXX")
  if ! _dots_download "$url" "$tmp"; then
    rm -f "$tmp"
    log_error "download failed: $url"
    return 1
  fi
  if ! _dots_check_sha "$tmp" "$sha"; then
    rm -f "$tmp"
    return 1
  fi
  run bash "$tmp" "$@" || rc=$?
  rm -f "$tmp"
  return "$rc"
}

# confirm MESSAGE: 0 for yes, 1 for no. --yes answers yes and dry-run assumes
# yes. With no terminal to ask on, an app process fails; the engine gets 2.
confirm() {
  local answer
  if [ "${DOTS_YES:-false}" = true ]; then
    log_debug "yes: $1"
    return 0
  fi
  if [ "${DOTS_DRY_RUN:-false}" = true ]; then
    _dots_log info "[dry-run] would ask: $1"
    return 0
  fi
  if [ ! -t 0 ]; then
    log_error "cannot ask \"$1\" without a terminal; set KEY in .env or use --yes"
    if [ "${DOTS_IN_RUNNER:-0}" = 1 ]; then exit 1; fi
    return 2
  fi
  read -r -p "$1 [y/N] " answer
  case $answer in y | Y | yes | YES | Yes) return 0 ;; esac
  return 1
}
