# shellcheck shell=bash
# Ubuntu: installed when fontconfig sees the font. Prints the pinned version.
has fc-list || return 1
[ -f "$FONT_DIR/.version" ] || return 1
fc-list : family | grep -i 'Iosevka Nerd Font' >/dev/null || return 1
cat "$FONT_DIR/.version"
