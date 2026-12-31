#!/usr/bin/env bats

setup() {
  load helpers
  setup_dots
  unset CODEX_HOME CODEX_INSTALL_DIR
  cp "$DOTS_REPO/apps/codex.sh" "$DOTS_ROOT/apps/"
  bin="$HOME/.local/bin"
  package="$HOME/.codex/packages/standalone"
  mkdir -p "$bin" "$package/current/bin"
}

@test "Codex reports its version, updates and removes only the standalone installation" {
  cat >"$package/current/bin/codex" <<'STUB'
#!/bin/sh
case "$1" in
  --version) echo "codex-cli 1.2.3" ;;
  update) touch "$HOME/updated" ;;
  *) exit 1 ;;
esac
STUB
  chmod +x "$package/current/bin/codex"
  ln -s "$package/current/bin/codex" "$bin/codex"
  ln -s "$package/current/bin/codex-code-mode-host" "$bin/codex-code-mode-host"
  touch "$HOME/.codex/config.toml" "$HOME/.codex/auth.json"

  [ "$(runner codex status)" = 1.2.3 ]
  runner codex update
  [ -f "$HOME/updated" ]
  DOTS_DRY_RUN=true runner codex delete
  [ -x "$bin/codex" ]
  runner codex delete
  [ ! -L "$bin/codex" ]
  [ ! -L "$bin/codex-code-mode-host" ]
  [ ! -e "$package" ]
  [ -f "$HOME/.codex/config.toml" ]
  [ -f "$HOME/.codex/auth.json" ]
}

@test "Codex install leaves an unrelated launcher alone" {
  ln -s /bin/sh "$bin/codex"
  run runner codex status
  [ "$status" -ne 0 ]
  run env DOTS_DRY_RUN=true bash "$DOTS_LIB/runner.sh" codex install
  [ "$status" -ne 0 ]
  [[ "$output" == *"refusing to overwrite"* ]]
  [ "$(changes)" = 0 ]
}

stub_release() {
  command -v jq >/dev/null || skip "requires jq"
  cat >"$HOME/install.sh" <<'STUB'
[ "$CODEX_NON_INTERACTIVE" = 1 ] && [ "$*" = "--release latest" ] || exit 1
touch "$HOME/installed"
STUB
  local sha
  sha=$(dots_sh 'dots_sha256 "$HOME/install.sh"')
  cat >"$HOME/release.json" <<JSON
{"draft":false,"prerelease":false,"assets":[
  {"name":"install.sh","browser_download_url":"https://example.org/v1/install.sh","digest":"sha256:$sha"}
]}
JSON
  cat >"$bin/curl" <<'STUB'
#!/usr/bin/env bash
case ${!#} in
  https://api.github.com/repos/openai/codex/releases/latest) cat "$HOME/release.json" ;;
  https://example.org/v1/install.sh)
    while [ "$1" != -o ]; do shift || exit 1; done
    cp "$HOME/install.sh" "$2" ;;
  *) exit 1 ;;
esac
STUB
  chmod +x "$bin/curl"
  PATH="$bin:$PATH"
}

@test "Codex uses the latest stable release installer and verifies its digest" {
  stub_release
  runner codex install
  [ -f "$HOME/installed" ]
}

@test "Codex rejects an installer that differs from its release digest" {
  stub_release
  echo '# tampered' >>"$HOME/install.sh"
  run runner codex install
  [ "$status" -ne 0 ]
  [[ "$output" == *"checksum mismatch"* ]]
  [ ! -e "$HOME/installed" ]
}
