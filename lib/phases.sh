#!/usr/bin/env bash
# Execution phases. Each phase runs across all apps (in DOTS_ORDER, reversed
# for delete) before the next one starts. Every app command runs in a fresh
# process through lib/runner.sh.

# dots_spawn APP CMD: runs one app command; stdout is the command's output.
dots_spawn() {
  : >"$DOTS_RUN_DIR/changes"
  : >"$DOTS_RUN_DIR/detail"
  : >"$DOTS_RUN_DIR/error"
  DOTS_CHANGES_FILE="$DOTS_RUN_DIR/changes" \
    DOTS_DETAIL_FILE="$DOTS_RUN_DIR/detail" \
    DOTS_ERROR_FILE="$DOTS_RUN_DIR/error" \
    bash "$DOTS_LIB/runner.sh" "$1" "$2"
}

# _dots_collect APP: folds the last spawn's changes and details into APP's result.
_dots_collect() {
  local line
  if [ -s "$DOTS_RUN_DIR/changes" ]; then dots_result_bump "$1" changed; fi
  while IFS= read -r line; do
    if [ -n "$line" ]; then dots_detail_add "$1" "$line"; fi
  done <"$DOTS_RUN_DIR/detail"
  return 0
}

_dots_last_error() {
  local err
  err=$(cat "$DOTS_RUN_DIR/error" 2>/dev/null || true)
  printf '%s' "${err:-exited with an error}"
}

# dots_run_order: prints the apps in the order the current phase visits them.
dots_run_order() {
  local i=$((${#DOTS_ORDER[@]} - 1))
  if [ "$DOTS_COMMAND" = delete ]; then
    while [ "$i" -ge 0 ]; do
      printf '%s\n' "${DOTS_ORDER[$i]}"
      i=$((i - 1))
    done
  else
    printf '%s\n' ${DOTS_ORDER[@]+"${DOTS_ORDER[@]}"}
  fi
}

# _dots_skip_dependents: after a failure with --continue-on-error, skips every
# app that depends on a failed app (for delete: every app a failed app needs).
_dots_skip_dependents() {
  local app broken
  for app in $(dots_run_order); do
    if dots_is_done "$app"; then continue; fi
    for broken in $DOTS_BROKEN; do
      if [ "$DOTS_COMMAND" = delete ]; then
        if dots_depends_on "$broken" "$app"; then
          dots_result_set "$app" skipped "needed by $broken, which failed"
          DOTS_BROKEN+=" $app"
          break
        fi
      elif dots_depends_on "$app" "$broken"; then
        dots_result_set "$app" skipped "dependency $broken failed"
        DOTS_BROKEN+=" $app"
        break
      fi
    done
  done
}

# dots_fail APP MESSAGE: marks APP failed. Without --continue-on-error the
# run stops (returns 1); with it, dependents are skipped and the run goes on.
dots_fail() {
  dots_result_set "$1" failed "$2"
  DOTS_BROKEN+=" $1"
  if [ "$DOTS_CONTINUE" = true ]; then
    log_warn "$1 failed; continuing"
    _dots_skip_dependents
    return 0
  fi
  DOTS_STOPPED=true
  _dots_skip_unvisited "$1 failed"
  return 1
}

# _dots_skip_unvisited REASON: when the run stops, apps the current phase has
# not reached yet are reported as skipped instead of ok.
_dots_skip_unvisited() {
  local app
  for app in $(dots_run_order); do
    if dots_is_done "$app"; then continue; fi
    case " $DOTS_VISITED " in *" $app "*) continue ;; esac
    dots_result_set "$app" skipped "not run: stopped after $1"
  done
}

# _dots_spawn_or_fail APP CMD: spawns, collects, and marks a failure.
_dots_spawn_or_fail() {
  if dots_spawn "$1" "$2"; then
    _dots_collect "$1"
    return 0
  fi
  _dots_collect "$1"
  dots_fail "$1" "$2: $(_dots_last_error)"
  return 1
}

# dots_status_of APP: prints the version (may be empty); returns 0 if installed.
dots_status_of() {
  local out
  out=$(dots_spawn "$1" status) || return 1
  printf '%s' "${out##*$'\n'}"
}

# --- phases ------------------------------------------------------------------

# dots_phase_bootstrap MODE: package manager, ~/.local/bin/dots, then each
# app's bootstrap step; then one apt-get update if any apt source changed
# (or, for update, to see new versions).
dots_phase_bootstrap() {
  local mode=$1 app
  log_info "bootstrap"
  DOTS_VISITED=''
  if ! dots_system_bootstrap; then
    log_error "system bootstrap failed"
    DOTS_STOPPED=true
    _dots_skip_unvisited "the system bootstrap failed"
    return 1
  fi
  for app in $(dots_run_order); do
    if dots_is_done "$app"; then continue; fi
    DOTS_VISITED+=" $app"
    # update leaves apps that are not installed alone, apt sources included.
    if [ "$mode" = update ] && ! dots_status_of "$app" >/dev/null; then
      dots_result_set "$app" skipped "not installed"
      continue
    fi
    if ! _dots_spawn_or_fail "$app" bootstrap && [ "$DOTS_STOPPED" = true ]; then return 1; fi
  done
  case $DOTS_OS in
    ubuntu)
      if [ -f "$(dots_apt_pending_file)" ] ||
        { [ "$DOTS_APT_UPDATED" != true ] && { [ "$mode" = update ] || _dots_apt_lists_empty; }; }; then
        if _dots_apt update; then
          rm -f "$(dots_apt_pending_file)"
        else
          log_error "apt-get update failed"
          DOTS_STOPPED=true
          DOTS_VISITED=''
          _dots_skip_unvisited "apt-get update failed"
          return 1
        fi
      fi
      ;;
    macos)
      if [ "$mode" = update ]; then run brew update || log_warn "brew update failed"; fi
      ;;
  esac
  return 0
}

_dots_install_one() {
  local app=$1 ver
  if ver=$(dots_status_of "$app"); then
    dots_detail_add "$app" "already installed"
    return 0
  fi
  log_info "installing $app"
  _dots_spawn_or_fail "$app" install || return 1
  if [ "$DOTS_DRY_RUN" = true ]; then
    dots_detail_add "$app" "would install"
  elif ver=$(dots_status_of "$app"); then
    dots_detail_add "$app" "installed${ver:+ $ver}"
  else
    dots_fail "$app" "install: finished, but status still reports not installed"
    return 1
  fi
}

_dots_update_one() {
  local app=$1 ver new
  if ! ver=$(dots_status_of "$app"); then
    dots_result_set "$app" skipped "not installed"
    return 0
  fi
  log_info "updating $app"
  _dots_spawn_or_fail "$app" update || return 1
  if [ "$DOTS_DRY_RUN" = true ] && [ "$(dots_result_get "$app")" = changed ]; then
    dots_detail_add "$app" "would update"
  elif [ "$(dots_result_get "$app")" = ok ]; then
    dots_detail_add "$app" "up to date${ver:+ ($ver)}"
  elif [ "$DOTS_DRY_RUN" != true ] && new=$(dots_status_of "$app"); then
    if [ -n "$ver" ] && [ -n "$new" ] && [ "$ver" != "$new" ]; then
      dots_detail_add "$app" "updated from $ver to $new"
    else
      dots_detail_add "$app" "updated${new:+ to $new}"
    fi
  fi
}

# _dots_configure_skipped APP: prints the apps that need APP and succeeds when
# APP was added only as a dependency and opts out of being configured.
_dots_configure_skipped() {
  local needers
  if [ "$(dots_meta "$1" configure_as_dep)" != false ]; then return 1; fi
  needers=$(dots_needed_by "$1")
  if [ -z "$needers" ]; then return 1; fi
  printf '%s' "$needers"
}

_dots_configure_one() {
  local needers
  # An app added only as a dependency stays as it is when it opts out. The
  # app is not marked skipped: it still takes part in verify, which checks
  # that it is installed but not its configs.
  if needers=$(_dots_configure_skipped "$1"); then
    dots_detail_add "$1" "configure skipped: needed by $needers"
    return 0
  fi
  log_info "configuring $1"
  _dots_spawn_or_fail "$1" configure
}

_dots_delete_one() {
  local app=$1 other rc ver
  if [ "$(dots_meta "$app" protected)" = true ] && ! _dots_in_list "$app" ${DOTS_CLI_APPS[@]+"${DOTS_CLI_APPS[@]}"}; then
    dots_result_set "$app" skipped "protected; name it to delete it"
    return 0
  fi
  if ! ver=$(dots_status_of "$app"); then
    dots_result_set "$app" skipped "not installed"
    return 0
  fi
  # Dependents come first in delete order, so an app in this run that was
  # skipped or failed is known by now to be staying.
  for other in $(dots_all_apps); do
    if _dots_in_list "$other" "${DOTS_ORDER[@]}" && ! dots_is_done "$other"; then continue; fi
    dots_meta_load "$other" || continue
    dots_depends_on "$other" "$app" || continue
    if dots_status_of "$other" >/dev/null; then
      dots_fail "$app" "needed by $other, which is installed"
      return 1
    fi
  done
  if [ "$(dots_meta "$app" protected)" = true ]; then
    rc=0
    confirm "$app is protected. Delete it?" || rc=$?
    case $rc in
      0) ;;
      1)
        dots_result_set "$app" skipped "protected; kept"
        return 0
        ;;
      *)
        dots_fail "$app" "delete: cannot confirm without a terminal; use --yes"
        return 1
        ;;
    esac
  fi
  log_info "deleting $app"
  _dots_spawn_or_fail "$app" delete || return 1
  if [ "$(dots_result_get "$app")" != changed ]; then return 0; fi
  if [ "$DOTS_DRY_RUN" = true ]; then
    dots_detail_add "$app" "would delete"
  else
    dots_detail_add "$app" "deleted${ver:+ $ver}"
  fi
}

# dots_phase PHASE: runs install, update, configure or delete across all apps.
dots_phase() {
  local phase=$1 app
  DOTS_VISITED=''
  for app in $(dots_run_order); do
    if dots_is_done "$app"; then continue; fi
    DOTS_VISITED+=" $app"
    if ! "_dots_${phase}_one" "$app" && [ "$DOTS_STOPPED" = true ]; then return 1; fi
  done
  return 0
}

# dots_phase_verify MODE: checks status and config links for every app that
# took part. Dry-run changed nothing, so there is nothing to verify.
dots_phase_verify() {
  local mode=$1 app cfg installed
  [ "$DOTS_DRY_RUN" = true ] && return 0
  log_info "verify"
  for app in $(dots_run_order); do
    if dots_is_done "$app"; then continue; fi
    installed=no
    if dots_status_of "$app" >/dev/null; then installed=yes; fi
    case $mode in
      install | update)
        if [ "$installed" = no ]; then
          dots_result_set "$app" failed "verify: not installed"
          continue
        fi
        ;;
      delete)
        if [ "$installed" = yes ]; then
          dots_result_set "$app" failed "verify: still installed"
          continue
        fi
        ;;
    esac
    # Configure left a skipped dependency's configs alone, so they are not ours
    # to check.
    if [ "$mode" != delete ] && _dots_configure_skipped "$app" >/dev/null; then continue; fi
    cfg=$(dots_spawn "$app" _configstatus) || cfg=unknown
    cfg=${cfg##*$'\n'}
    case $mode in
      delete)
        if [ "$cfg" = linked ]; then dots_detail_add "$app" "configs still linked"; fi
        ;;
      *)
        case $cfg in
          linked | none) ;;
          *)
            dots_detail_add "$app" "configs: $cfg"
            log_warn "$app configs are $cfg (see: dots status -v $app)"
            ;;
        esac
        ;;
    esac
  done
  return 0
}
