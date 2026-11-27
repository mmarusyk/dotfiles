# shellcheck shell=bash
# Ubuntu: installed when ~/.local/bin/rtk runs. Prints its version.
[ -x "$RTK_BIN" ] || return 1
"$RTK_BIN" --version 2>/dev/null | awk 'NR == 1 {print $2}'
