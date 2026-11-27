# shellcheck shell=bash
# Ubuntu: remove the font only. fontconfig and xz-utils are shared system
# tools, so they stay.
if [ -d "$FONT_DIR" ]; then
  run rm -rf "$FONT_DIR"
  if has fc-cache; then run fc-cache -f; fi
fi
