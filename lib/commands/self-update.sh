#!/usr/bin/env bash
# dots self-update: fast-forwards the repo to its remote. Refuses with
# uncommitted changes or a diverged history. Does not run install afterwards.

dots_cmd_self_update() {
  local git_root counts ahead behind old
  git_root=(git -C "$DOTS_ROOT")
  if ! "${git_root[@]}" rev-parse --git-dir >/dev/null 2>&1; then
    log_error "$DOTS_ROOT is not a git repo"
    return 1
  fi
  if [ -n "$("${git_root[@]}" status --porcelain)" ]; then
    log_error "uncommitted changes in $DOTS_ROOT; commit or stash them first"
    return 1
  fi
  if ! "${git_root[@]}" rev-parse --abbrev-ref '@{u}' >/dev/null 2>&1; then
    log_error "the current branch has no upstream to update from"
    return 1
  fi
  log_info "fetching"
  if ! "${git_root[@]}" fetch --quiet; then
    log_error "git fetch failed"
    return 1
  fi
  counts=$("${git_root[@]}" rev-list --left-right --count 'HEAD...@{u}')
  ahead=${counts%%[[:space:]]*}
  behind=${counts##*[[:space:]]}
  if [ "$ahead" -eq 0 ] && [ "$behind" -eq 0 ]; then
    log_ok "already up to date"
  elif [ "$behind" -eq 0 ]; then
    log_ok "nothing to pull; $ahead local commit(s) not pushed yet"
  elif [ "$ahead" -eq 0 ]; then
    old=$("${git_root[@]}" rev-parse HEAD)
    run "${git_root[@]}" merge --ff-only --quiet '@{u}' || return 1
    if [ "$DOTS_DRY_RUN" = true ]; then
      "${git_root[@]}" log --oneline 'HEAD..@{u}'
    else
      log_ok "updated; new commits:"
      "${git_root[@]}" log --oneline "$old..HEAD"
    fi
    log_info "run 'dots install' to apply them"
  else
    log_error "local and remote have diverged ($ahead ahead, $behind behind); resolve it with git first"
    return 1
  fi
}
