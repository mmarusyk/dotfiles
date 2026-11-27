#!/usr/bin/env bash
# Visual Studio Code, its settings and extensions. Ubuntu: snap. macOS: cask.
# settings.json is copied, not linked, because VS Code rewrites it.
# shellcheck disable=SC2034  # app data, read by the engine
SNAP="code"
SNAP_CLASSIC=true
CASK="visual-studio-code"
COPY=(".config/Code/User/settings.json" "Library/Application Support/Code/User/settings.json")

# Top-level only; VS Code installs their dependencies (C# runtime, Containers).
VSCODE_EXTENSIONS="vscodevim.vim anthropic.claude-code ms-dotnettools.csdevkit ms-azuretools.vscode-docker ms-vscode-remote.remote-containers"

app_configure() {
  local ext installed
  dots_next
  if ! has code; then
    if [ "$DOTS_DRY_RUN" = true ]; then
      _dots_log info "[dry-run] would install extensions: $VSCODE_EXTENSIONS"
      return 0
    fi
    log_error "the code command is not on PATH"
    return 1
  fi
  installed=$(code --list-extensions 2>/dev/null | tr '[:upper:]' '[:lower:]') || installed=''
  for ext in $VSCODE_EXTENSIONS; do
    case $'\n'"$installed"$'\n' in
      *$'\n'"$ext"$'\n'*) ;;
      *)
        run code --install-extension "$ext"
        dots_detail "extension $ext"
        ;;
    esac
  done
}
