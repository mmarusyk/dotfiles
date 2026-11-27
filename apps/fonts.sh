#!/usr/bin/env bash
# Iosevka Nerd Font. macOS: Homebrew cask. Ubuntu: apps/fonts/ubuntu/*.sh
# install a pinned release into the user's font folder (no sudo).
# shellcheck disable=SC2034  # app data, read by the engine
DEPENDS=(core)
APT="fontconfig xz-utils"   # tools the ubuntu scripts need
CASK="font-iosevka-nerd-font"

FONT_VERSION="v3.5.1"
FONT_URL="https://github.com/ryanoasis/nerd-fonts/releases/download/$FONT_VERSION/Iosevka.tar.xz"
FONT_SHA256="3b94ea1dc3955756762f977b7677bca671947dd56bc755a6f8465a8e83b5f257"  # from the release's SHA-256.txt
FONT_DIR="$HOME/.local/share/fonts/IosevkaNerdFont"

# fonts_install_pinned: downloads, checks and unpacks FONT_VERSION into FONT_DIR.
fonts_install_pinned() {
  local tmpd
  tmpd=$(mktemp -d "${TMPDIR:-/tmp}/dots-fonts.XXXXXX")
  dots_fetch "$FONT_URL" "$tmpd/Iosevka.tar.xz" "$FONT_SHA256" || { rm -rf "$tmpd"; return 1; }
  if [ -d "$FONT_DIR" ]; then run rm -rf "$FONT_DIR"; fi
  run mkdir -p "$FONT_DIR"
  run tar -xJf "$tmpd/Iosevka.tar.xz" -C "$FONT_DIR"
  run bash -c 'printf "%s\n" "$1" > "$2"' _ "$FONT_VERSION" "$FONT_DIR/.version"
  # The desktop may rebuild the cache for the new folder at the same moment;
  # fontconfig rebuilds a missing cache itself, so this is not fatal.
  if ! run fc-cache -f "$FONT_DIR"; then
    log_warn "fc-cache failed; the fonts are installed and the cache is rebuilt on next use"
  fi
  rm -rf "$tmpd"
}
