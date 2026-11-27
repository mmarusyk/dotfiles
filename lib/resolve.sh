#!/usr/bin/env bash
# Command resolver and config resolver.
#
# Command lookup for command C, app A, on OS O (first match wins):
#   1. apps/A/O/C.sh   2. apps/A/C.sh   3. function app_C in apps/A.sh
#   4. the engine default dots_default_C
# Inside any level, dots_next runs the next level down.

# dots_resolve_cmd APP CMD FROM_LEVEL: sets DOTS_RES_LEVEL, DOTS_RES_KIND
# (file, func, default or none) and DOTS_RES_TARGET.
dots_resolve_cmd() {
  local dir="$DOTS_ROOT/apps/$1" cmd=$2 level=${3:-1}
  DOTS_RES_KIND=none
  DOTS_RES_TARGET=''
  while [ "$level" -le 4 ]; do
    DOTS_RES_LEVEL=$level
    case $level in
      1) if [ -f "$dir/$DOTS_OS/$cmd.sh" ]; then DOTS_RES_KIND=file DOTS_RES_TARGET="$dir/$DOTS_OS/$cmd.sh"; return 0; fi ;;
      2) if [ -f "$dir/$cmd.sh" ]; then DOTS_RES_KIND=file DOTS_RES_TARGET="$dir/$cmd.sh"; return 0; fi ;;
      3) if declare -F "app_$cmd" >/dev/null; then DOTS_RES_KIND=func DOTS_RES_TARGET="app_$cmd"; return 0; fi ;;
      4) DOTS_RES_KIND=default DOTS_RES_TARGET="dots_default_$cmd"; return 0 ;;
    esac
    level=$((level + 1))
  done
  DOTS_RES_LEVEL=5
}

# _dots_dispatch FROM_LEVEL: runs DOTS_CMD for DOTS_APP from that level down.
_dots_dispatch() {
  local saved=${DOTS_LEVEL:-0} rc
  dots_resolve_cmd "$DOTS_APP" "$DOTS_CMD" "$1"
  if [ "$DOTS_RES_KIND" = none ]; then
    log_error "dots_next: no level below ${saved} for '$DOTS_CMD'"
    return 1
  fi
  log_debug "$DOTS_CMD: level $DOTS_RES_LEVEL ($DOTS_RES_KIND ${DOTS_RES_TARGET#"$DOTS_ROOT"/})"
  DOTS_LEVEL=$DOTS_RES_LEVEL
  # shellcheck source=/dev/null
  case $DOTS_RES_KIND in
    file) . "$DOTS_RES_TARGET" ;;
    *) "$DOTS_RES_TARGET" ;;
  esac
  rc=$?
  DOTS_LEVEL=$saved
  return "$rc"
}

dots_next() { _dots_dispatch $((${DOTS_LEVEL:-0} + 1)); }

# _dots_list_files DIR [PRUNE]: relative paths of files under DIR, sorted.
# With PRUNE, the reserved OS folders at the top are left out.
_dots_list_files() {
  if [ -n "${2:-}" ]; then
    (cd "$1" && find . \( -path ./ubuntu -o -path ./macos \) -prune -o \( -type f -o -type l \) -print)
  else
    (cd "$1" && find . \( -type f -o -type l \) -print)
  fi | sed 's|^\./||' | LC_ALL=C sort
}

# dots_config_files APP: sets DOTS_CFG_TARGETS (paths relative to $HOME, with
# .tmpl removed) and DOTS_CFG_SOURCES. configs/A/O/path beats configs/A/path,
# file by file.
dots_config_files() {
  local base="$DOTS_ROOT/configs/$1" rel target os_targets=$'\n'
  DOTS_CFG_TARGETS=()
  DOTS_CFG_SOURCES=()
  [ -d "$base" ] || return 0
  if [ -d "$base/$DOTS_OS" ]; then
    while IFS= read -r rel; do
      [ -n "$rel" ] || continue
      target=${rel%.tmpl}
      DOTS_CFG_TARGETS+=("$target")
      DOTS_CFG_SOURCES+=("$base/$DOTS_OS/$rel")
      os_targets+="$target"$'\n'
    done < <(_dots_list_files "$base/$DOTS_OS")
  fi
  while IFS= read -r rel; do
    [ -n "$rel" ] || continue
    target=${rel%.tmpl}
    case $os_targets in *$'\n'"$target"$'\n'*) continue ;; esac
    DOTS_CFG_TARGETS+=("$target")
    DOTS_CFG_SOURCES+=("$base/$rel")
  done < <(_dots_list_files "$base" prune)
}
