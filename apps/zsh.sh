#!/usr/bin/env bash
# zsh with oh-my-zsh, set as the login shell.
# shellcheck disable=SC2034  # app data, read by the engine
DEPENDS=(core git)
APT="zsh"
BREW="zsh"

# oh-my-zsh installer pinned to a commit. Upstream publishes no checksum, so
# moving to a newer version means updating both lines.
OMZ_URL="https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/abfce729ab56543b976b08ef34a54b3dc57601a4/tools/install.sh"
OMZ_SHA256="3f9f1b6269deddc51cdcab2a689f54821e6e62c24401f970de4bfafad328b2ef"
OMZ_DIR="$HOME/.oh-my-zsh"

_zsh_login_shell() {
  case $DOTS_OS in
    macos) dscl . -read "/Users/$(id -un)" UserShell | awk '{print $2}' ;;
    *) getent passwd "$(id -un)" | cut -d: -f7 ;;
  esac
}

_zsh_set_login_shell() {
  case $DOTS_OS in
    macos) run chsh -s "$1" ;;
    *) run sudo chsh -s "$1" "$(id -un)" ;;
  esac
  dots_detail "login shell → $1"
}

app_status() {
  dots_next || return 1
  [ -d "$OMZ_DIR" ]
}

app_install() {
  local had_zshrc=false
  dots_next
  if [ -d "$OMZ_DIR" ]; then return 0; fi
  if [ -e "$HOME/.zshrc" ] || [ -L "$HOME/.zshrc" ]; then had_zshrc=true; fi
  dots_run_script "$OMZ_URL" "$OMZ_SHA256" -- --unattended --keep-zshrc
  # With no ~/.zshrc the installer writes its template; configure links ours.
  if [ "$had_zshrc" = false ] && [ -f "$HOME/.zshrc" ] && [ ! -L "$HOME/.zshrc" ]; then
    run rm -f "$HOME/.zshrc"
  fi
}

app_configure() {
  local zsh_path
  dots_next
  zsh_path=$(command -v zsh || true)
  if [ -z "$zsh_path" ]; then
    if [ "$DOTS_DRY_RUN" = true ]; then
      _dots_log info "[dry-run] would set the login shell to zsh"
      return 0
    fi
    log_error "zsh is not installed"
    return 1
  fi
  if [ "$DOTS_OS" = macos ] && ! grep -Fx "$zsh_path" /etc/shells >/dev/null; then
    run sudo bash -c 'printf "%s\n" "$1" >> /etc/shells' _ "$zsh_path"
  fi
  if [ "$(_zsh_login_shell)" != "$zsh_path" ]; then
    _zsh_set_login_shell "$zsh_path"
  fi
}

app_delete() {
  case $(_zsh_login_shell) in
    *zsh) _zsh_set_login_shell /bin/bash ;;
  esac
  if [ -d "$OMZ_DIR" ]; then run rm -rf "$OMZ_DIR"; fi
  dots_next
}
