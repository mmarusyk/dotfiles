#!/usr/bin/env bash
# dots doctor: checks the machine and the repo. Read-only. Returns 1 if any
# check fails; warnings do not fail.

_dots_doc() { # ok|warn|fail CHECK DETAIL
  local mark
  case $1 in
    ok) mark='ok  ' ;;
    warn) mark='warn' ;;
    fail)
      mark='FAIL'
      DOTS_DOCTOR_FAILED=true
      ;;
  esac
  printf '%s  %-22s %s\n' "$mark" "$2" "$3"
}

_dots_doc_reachable() { # NAME URL
  if curl -fsS --max-time 8 -o /dev/null "$2" 2>/dev/null; then
    _dots_doc ok "network: $1" "$2"
  else
    _dots_doc fail "network: $1" "cannot reach $2"
  fi
}

# _dots_apt_mirror: the first apt mirror URL, or the Ubuntu archive.
_dots_apt_mirror() {
  local uri
  uri=$(grep -hs -m1 '^URIs:' /etc/apt/sources.list.d/ubuntu.sources | awk '{print $2}') || true
  if [ -z "$uri" ]; then
    uri=$(grep -hs -m1 '^deb ' /etc/apt/sources.list | awk '{print $2}' | head -1) || true
  fi
  printf '%s' "${uri:-http://archive.ubuntu.com/ubuntu/}"
}

_dots_doc_env_keys() {
  local example="$DOTS_ROOT/.env.example" key missing=''
  [ -f "$example" ] || return 0
  for key in $(grep -E '^[A-Z_][A-Z0-9_]*=' "$example" | cut -d= -f1); do
    if [ -z "${!key-}" ]; then missing+=" $key"; fi
  done
  if [ -n "$missing" ]; then
    _dots_doc warn ".env keys" "not set:$missing (you will be asked)"
  else
    _dots_doc ok ".env keys" "all keys from .env.example are set"
  fi
}

_dots_doc_apps() {
  local app dep bad=''
  for app in $(dots_all_apps); do
    if ! [[ $app =~ $DOTS_APP_NAME_RE ]]; then
      bad+=" $app (bad name)"
      continue
    fi
    if ! dots_meta_load "$app"; then
      bad+=" $app (does not load)"
      continue
    fi
    if [ "$(dots_meta "$app" contract)" != yes ]; then bad+=" $app (no status and no package data)"; fi
    for dep in $(dots_meta "$app" deps); do
      dots_app_exists "$dep" || bad+=" $app (unknown dependency $dep)"
    done
  done
  if [ -n "$bad" ]; then
    _dots_doc fail "app contract" "${bad# }"
  else
    _dots_doc ok "app contract" "$(dots_all_apps | wc -l | tr -d ' ') apps follow the contract"
  fi
  DOTS_TARGETS=()
  while IFS= read -r app; do DOTS_TARGETS+=("$app"); done < <(dots_all_apps)
  if dots_sort 2>/dev/null; then
    _dots_doc ok "dependencies" "no cycles"
  else
    _dots_doc fail "dependencies" "$(dots_sort 2>&1 | tail -1 | sed 's/^ *✗ //')"
  fi
}

# _dots_doc_links: recorded symlinks that point into the repo but are broken.
_dots_doc_links() {
  local list mode target broken=''
  for list in "$DOTS_STATE"/links/*.list; do
    [ -f "$list" ] || continue
    while IFS=$'\t' read -r mode target _ _; do
      if [ "$mode" = link ] && [ -L "$HOME/$target" ] && [ ! -e "$HOME/$target" ]; then
        broken+=" ~/$target"
      fi
    done <"$list"
  done
  if [ -n "$broken" ]; then
    _dots_doc fail "config links" "broken:$broken (run dots configure)"
  else
    _dots_doc ok "config links" "no broken links into the repo"
  fi
}

_dots_doc_lock() {
  local pid
  if [ ! -d "$DOTS_STATE/lock" ]; then
    _dots_doc ok "lock" "no lock held"
    return 0
  fi
  pid=$(cat "$DOTS_STATE/lock/pid" 2>/dev/null || true)
  if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
    _dots_doc warn "lock" "held by running PID $pid"
  else
    _dots_doc warn "lock" "stale lock from PID ${pid:-unknown}; the next run clears it"
  fi
}

_dots_doc_repo() {
  local branch upstream remote local_sha remote_sha
  if ! git -C "$DOTS_ROOT" rev-parse --git-dir >/dev/null 2>&1; then
    _dots_doc warn "repo" "$DOTS_ROOT is not a git repo"
    return 0
  fi
  if [ -n "$(git -C "$DOTS_ROOT" status --porcelain)" ]; then
    _dots_doc warn "repo" "uncommitted changes in $DOTS_ROOT"
  else
    _dots_doc ok "repo" "clean"
  fi
  branch=$(git -C "$DOTS_ROOT" symbolic-ref --short -q HEAD) || branch=''
  upstream=$(git -C "$DOTS_ROOT" rev-parse --abbrev-ref '@{u}' 2>/dev/null) || upstream=''
  if [ -z "$branch" ] || [ -z "$upstream" ]; then
    _dots_doc warn "repo remote" "no upstream branch to compare with"
    return 0
  fi
  remote=${upstream%%/*}
  local_sha=$(git -C "$DOTS_ROOT" rev-parse HEAD)
  remote_sha=$(git -C "$DOTS_ROOT" ls-remote "$remote" "refs/heads/${upstream#*/}" 2>/dev/null | cut -f1) || remote_sha=''
  if [ -z "$remote_sha" ]; then
    _dots_doc warn "repo remote" "cannot read $upstream"
  elif [ "$remote_sha" = "$local_sha" ] || git -C "$DOTS_ROOT" merge-base --is-ancestor "$remote_sha" HEAD 2>/dev/null; then
    _dots_doc ok "repo remote" "not behind $upstream"
  else
    _dots_doc warn "repo remote" "behind $upstream; run dots self-update"
  fi
}

dots_cmd_doctor() {
  local link="$HOME/.local/bin/dots"
  DOTS_DOCTOR_FAILED=false

  case $DOTS_OS in
    ubuntu | macos) _dots_doc ok "os" "$DOTS_OS $DOTS_OS_VERSION $DOTS_ARCH" ;;
    *) _dots_doc fail "os" "unsupported (only ubuntu and macos)" ;;
  esac
  _dots_doc ok "bash" "$BASH_VERSION"

  if [ "$(id -u)" = 0 ]; then
    _dots_doc fail "user" "running as root; run dots as your normal user"
  else
    _dots_doc ok "user" "$(id -un)"
  fi
  if has sudo; then _dots_doc ok "sudo" "$(command -v sudo)"; else _dots_doc fail "sudo" "not installed"; fi

  if has curl; then
    _dots_doc_reachable github https://github.com
    case $DOTS_OS in
      ubuntu) _dots_doc_reachable "package mirror" "$(_dots_apt_mirror)" ;;
      macos) _dots_doc_reachable "package mirror" https://formulae.brew.sh ;;
    esac
  else
    _dots_doc warn "network" "curl not installed; dots install adds it"
  fi

  case $DOTS_OS in
    ubuntu) if has apt-get; then _dots_doc ok "package manager" "apt-get"; else _dots_doc fail "package manager" "apt-get not found"; fi ;;
    macos) if dots_brew_path; then _dots_doc ok "package manager" "$(command -v brew)"; else _dots_doc warn "package manager" "Homebrew not installed; dots install adds it"; fi ;;
  esac

  case ":$PATH:" in
    *":$HOME/.local/bin:"*) _dots_doc ok "PATH" "$HOME/.local/bin is on PATH" ;;
    *) _dots_doc warn "PATH" "$HOME/.local/bin is not on PATH" ;;
  esac
  if [ -L "$link" ] && [ "$(readlink "$link")" = "$DOTS_ROOT/bin/dots" ]; then
    _dots_doc ok "dots link" "$link"
  else
    _dots_doc warn "dots link" "$link does not point to this repo; dots install creates it"
  fi

  if dots_env_check 2>/dev/null; then
    if [ -f "$(dots_env_file)" ]; then _dots_doc ok ".env" "parses"; else _dots_doc ok ".env" "none yet"; fi
    dots_env_load 2>/dev/null || true
    _dots_doc_env_keys
  else
    _dots_doc fail ".env" "$(dots_env_check 2>&1 | sed 's/^ *✗ //')"
  fi

  if [ "$DOTS_OS" != unknown ]; then _dots_doc_apps; fi
  _dots_doc_links
  _dots_doc_lock
  _dots_doc_repo

  [ "$DOTS_DOCTOR_FAILED" = false ]
}
