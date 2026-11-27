#!/usr/bin/env bash
# OS detector. Sets and exports DOTS_OS (ubuntu, macos or unknown),
# DOTS_OS_VERSION, DOTS_ARCH and DOTS_DESKTOP.

# _dots_os_release_value KEY FILE: reads one value from os-release without
# executing the file.
_dots_os_release_value() {
  local line
  line=$(grep -m1 "^$1=" "$2" 2>/dev/null) || return 0
  line=${line#*=}
  line=${line#\"}
  line=${line%\"}
  printf '%s' "$line"
}

dots_detect_os() {
  DOTS_OS=unknown
  DOTS_OS_VERSION=''
  DOTS_ARCH=$(uname -m)
  DOTS_DESKTOP=none
  case $(uname -s) in
    Darwin)
      DOTS_OS=macos
      DOTS_OS_VERSION=$(sw_vers -productVersion 2>/dev/null || true)
      DOTS_DESKTOP=macos
      ;;
    Linux)
      local release=${DOTS_OS_RELEASE:-/etc/os-release}
      if [ "$(_dots_os_release_value ID "$release")" = ubuntu ]; then
        DOTS_OS=ubuntu
        DOTS_OS_VERSION=$(_dots_os_release_value VERSION_ID "$release")
      fi
      if [ -n "${XDG_CURRENT_DESKTOP:-}" ]; then
        DOTS_DESKTOP=$(printf '%s' "$XDG_CURRENT_DESKTOP" | tr '[:upper:]' '[:lower:]')
      fi
      ;;
  esac
  export DOTS_OS DOTS_OS_VERSION DOTS_ARCH DOTS_DESKTOP
}
