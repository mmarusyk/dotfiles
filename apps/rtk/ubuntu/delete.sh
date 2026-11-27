# shellcheck shell=bash
# Ubuntu: remove the config and the binary.
dots_unlink_app "$DOTS_APP"
if [ -e "$RTK_BIN" ]; then run rm -f "$RTK_BIN"; fi
