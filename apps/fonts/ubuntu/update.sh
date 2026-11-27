# shellcheck shell=bash
# Ubuntu: upgrade the helper packages, and reinstall the font if the pin moved.
dots_next
if [ "$(cat "$FONT_DIR/.version" 2>/dev/null || true)" != "$FONT_VERSION" ]; then
  fonts_install_pinned
fi
