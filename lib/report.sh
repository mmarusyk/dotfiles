#!/usr/bin/env bash
# Per-app results and the terminal report. Results are ok, changed, failed,
# skipped or unsupported, kept in DOTS_RES_<app> / DOTS_DET_<app>.

dots_result_get() {
  local v
  v="DOTS_RES_$(_dots_san "$1")"
  printf '%s' "${!v:-ok}"
}

dots_result_set() {
  printf -v "DOTS_RES_$(_dots_san "$1")" '%s' "$2"
  if [ -n "${3:-}" ]; then dots_detail_add "$1" "$3"; fi
}

# dots_result_bump APP RESULT: keeps the worse of the current and new result.
dots_result_bump() {
  case $2 in
    failed) dots_result_set "$1" failed ;;
    changed) if [ "$(dots_result_get "$1")" = ok ]; then dots_result_set "$1" changed; fi ;;
  esac
}

dots_detail_add() {
  local v cur
  v="DOTS_DET_$(_dots_san "$1")"
  cur=${!v-}
  printf -v "$v" '%s' "${cur:+$cur · }$2"
}

dots_detail_get() {
  local v
  v="DOTS_DET_$(_dots_san "$1")"
  printf '%s' "${!v-}"
}

# dots_is_done APP: the app takes no further part in this run.
dots_is_done() {
  case $(dots_result_get "$1") in failed | skipped | unsupported) return 0 ;; esac
  return 1
}

dots_any_failed() {
  local app
  for app in ${DOTS_ORDER[@]+"${DOTS_ORDER[@]}"}; do
    if [ "$(dots_result_get "$app")" = failed ]; then return 0; fi
  done
  return 1
}

dots_scope_label() {
  if [ "${#DOTS_CLI_APPS[@]}" -gt 0 ]; then
    printf 'apps %s' "${DOTS_CLI_APPS[*]}"
  else
    printf 'profile %s' "$DOTS_PROFILE"
  fi
}

# shellcheck disable=SC2034  # DOTS_REPORT_DONE is read by lib/guard.sh
dots_report_print() {
  local app w=3 result n_ok=0 n_changed=0 n_failed=0 n_skipped=0 n_unsupported=0 summary dry=''
  DOTS_REPORT_DONE=true
  for app in ${DOTS_ORDER[@]+"${DOTS_ORDER[@]}"}; do
    if [ "${#app}" -gt "$w" ]; then w=${#app}; fi
  done
  w=$((w + 2))
  if [ "$DOTS_DRY_RUN" = true ]; then dry=' · dry-run'; fi
  printf '\ndots %s · %s · %s %s %s · %ss%s\n' "$DOTS_COMMAND" "$(dots_scope_label)" \
    "$DOTS_OS" "$DOTS_OS_VERSION" "$DOTS_ARCH" "$SECONDS" "$dry"
  printf "%-${w}s%-10s%s\n" APP RESULT DETAIL
  for app in ${DOTS_ORDER[@]+"${DOTS_ORDER[@]}"}; do
    result=$(dots_result_get "$app")
    case $result in
      ok) n_ok=$((n_ok + 1)) ;;
      changed) n_changed=$((n_changed + 1)) ;;
      failed) n_failed=$((n_failed + 1)) ;;
      skipped) n_skipped=$((n_skipped + 1)) ;;
      unsupported) n_unsupported=$((n_unsupported + 1)) ;;
    esac
    printf "%-${w}s%-10s%s\n" "$app" "$result" "$(dots_mask "$(dots_detail_get "$app")")"
  done
  summary="$n_ok ok · $n_changed changed · $n_failed failed · $n_skipped skipped"
  if [ "$n_unsupported" -gt 0 ]; then summary+=" · $n_unsupported unsupported"; fi
  printf 'Summary: %s\n' "$summary"
  if [ -d "$DOTS_STATE/backups/$DOTS_RUN_ID" ]; then
    printf 'Backups: %s\n' "$DOTS_STATE/backups/$DOTS_RUN_ID"
  fi
  if [ -n "${DOTS_LOG_FILE:-}" ]; then printf 'Log: %s\n' "$DOTS_LOG_FILE"; fi
}
