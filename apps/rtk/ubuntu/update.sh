# shellcheck shell=bash
# Ubuntu: reinstall when the pinned version moved.
if [ "$("$RTK_BIN" --version 2>/dev/null | awk 'NR == 1 {print $2}')" != "${RTK_VERSION#v}" ]; then
  rtk_install_pinned
fi
