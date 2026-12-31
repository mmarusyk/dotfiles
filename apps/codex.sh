#!/usr/bin/env bash
# Verify the latest stable installer against its GitHub release digest.
# shellcheck disable=SC2034  # app data, read by the engine
DEPENDS=(core)
MERGE=(.codex/config.toml)

CODEX_RELEASE_API="https://api.github.com/repos/openai/codex/releases/latest"
CODEX_BIN_DIR="${CODEX_INSTALL_DIR:-$HOME/.local/bin}"
CODEX_PACKAGE="${CODEX_HOME:-$HOME/.codex}/packages/standalone"

# Only manage the launchers created by the standalone installer.
_codex_launcher() {
  [ "$(readlink "$CODEX_BIN_DIR/$1")" = "$CODEX_PACKAGE/current/bin/$1" ]
}

app_status() {
  _codex_launcher codex || return 1
  "$CODEX_BIN_DIR/codex" --version 2>/dev/null | awk 'NR == 1 {print $2}'
}

app_install() {
  local name installer url sha
  for name in codex codex-code-mode-host; do
    if { [ -e "$CODEX_BIN_DIR/$name" ] || [ -L "$CODEX_BIN_DIR/$name" ]; } && ! _codex_launcher "$name"; then
      log_error "refusing to overwrite $CODEX_BIN_DIR/$name"
      return 1
    fi
  done
  # Resolve both values together so a new release cannot race the download.
  installer=$(curl -fsSL "$CODEX_RELEASE_API" | jq -er '
    select(.draft == false and .prerelease == false)
    | .assets[] | select(.name == "install.sh")
    | select(.digest | test("^sha256:[0-9a-f]{64}$"))
    | [.browser_download_url, (.digest | ltrimstr("sha256:"))] | @tsv
  ') || {
    log_error "cannot resolve the stable Codex installer and SHA-256 from $CODEX_RELEASE_API"
    return 1
  }
  read -r url sha <<<"$installer"
  # Keep the installer from editing shell profiles or launching Codex.
  PATH="$CODEX_BIN_DIR:$PATH" CODEX_NON_INTERACTIVE=1 \
    dots_run_script "$url" "$sha" -- --release latest
}

app_merge_target() { printf '%s/config.toml' "${CODEX_HOME:-$HOME/.codex}"; }

# Use a Python with the standard TOML parser. On macOS, the system Python
# may precede Homebrew's Python on PATH.
_codex_python() {
  local py
  for py in python3 /usr/bin/python3 /opt/homebrew/bin/python3 /usr/local/bin/python3; do
    if "$py" -I -c 'import tomllib' 2>/dev/null; then
      printf '%s' "$py"
      return 0
    fi
  done
  return 1
}

# Bootstrap also runs when the CLI was already installed before dots managed
# config.toml. Leave the shared interpreter in place on delete.
app_bootstrap() {
  if ! _codex_python >/dev/null; then
    APT=python3 BREW=python dots_default_install
  fi
}

app_merge_config() {
  local src=$1 dest=$2 action=$3 py rc=0
  local helper="$DOTS_ROOT/apps/codex/merge.py"
  if ! py=$(_codex_python); then
    if [ "$action" = apply ] && [ "$DOTS_DRY_RUN" = true ]; then
      run python3 -I "$helper" "$src" "$dest" apply
      return
    fi
    log_error "Codex settings need Python 3.11 or newer"
    return 1
  fi
  # Exit 3 means the input is valid and needs merging.
  "$py" -I "$helper" "$src" "$dest" check || rc=$?
  if [ "$rc" -eq 0 ]; then return 0; fi
  [ "$rc" -eq 3 ] && [ "$action" = apply ] || return 1
  run "$py" -I "$helper" "$src" "$dest" apply || return 1
  dots_detail "merged Codex settings"
}

app_update() {
  run "$CODEX_BIN_DIR/codex" update
  dots_link_app "$DOTS_APP"
}

app_delete() {
  local name
  for name in codex codex-code-mode-host; do
    if _codex_launcher "$name"; then run rm -f "$CODEX_BIN_DIR/$name"; fi
  done
  if [ -d "$CODEX_PACKAGE" ]; then run rm -rf "$CODEX_PACKAGE"; fi
}
