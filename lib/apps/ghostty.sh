#!/usr/bin/env bash

custom_install_ghostty() {
  if command -v ghostty &>/dev/null; then
    log_info "Ghostty already installed"
  else
    case $DETECTED_OS in
      ubuntu) run_cmd sudo snap install ghostty --classic ;;
      macos)  run_cmd brew install --cask ghostty ;;
    esac
  fi
  config_ghostty
}

config_ghostty() {
  link_config "$ROOT_DIR/config/ghostty/config.ghostty" "$HOME/.config/ghostty/config.ghostty"
}

custom_update_ghostty() {
  case $DETECTED_OS in
    ubuntu) run_cmd sudo snap refresh ghostty ;;
    macos)  run_cmd brew upgrade --cask ghostty ;;
  esac
}

custom_destroy_ghostty() {
  case $DETECTED_OS in
    ubuntu) run_cmd sudo snap remove ghostty ;;
    macos)  run_cmd brew uninstall --cask ghostty ;;
  esac
}
