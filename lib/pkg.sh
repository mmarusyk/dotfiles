#!/usr/bin/env bash
# Package adapters (apt, snap, brew, mise) and the engine defaults for
# bootstrap, install, update, delete and status. App data, space-separated:
#   APT, SNAP (+ SNAP_CLASSIC=true)   ubuntu
#   BREW, CASK                        macos
#   MISE ("tool@version ...")         both; global mise tools
#   APT_KEY, APT_REPO, BREW_TAP       third-party sources

DOTS_APT_KEYRINGS=/etc/apt/keyrings
DOTS_APT_SOURCES=/etc/apt/sources.list.d

# _dots_words OUT STRING: splits STRING on spaces into array OUT.
_dots_words() {
  read -r -a "$1" <<<"$2"
}

# dots_has_pkg_data: true if the app has packages for the current OS.
dots_has_pkg_data() {
  case $DOTS_OS in
    ubuntu) [ -n "${APT:-}${SNAP:-}${MISE:-}" ] ;;
    macos) [ -n "${BREW:-}${CASK:-}${MISE:-}" ] ;;
    *) return 1 ;;
  esac
}

_dots_apt_installed() {
  [ "$(dpkg-query -W -f='${Status}' "$1" 2>/dev/null)" = "install ok installed" ]
}

_dots_brew_installed() { # KIND(formula|cask) NAME
  brew list "--$1" --versions "$2" >/dev/null 2>&1
}

_dots_snap_installed() {
  snap list "$1" >/dev/null 2>&1
}

# _dots_mise_installed TOOL: TOOL is installed and set globally.
_dots_mise_installed() {
  local out
  has mise || return 1
  out=$(mise ls --global --installed "$1" 2>/dev/null) || return 1
  [ -n "$out" ]
}

# _dots_apt ARGS... : apt-get as root, never interactive.
_dots_apt() {
  run sudo env DEBIAN_FRONTEND=noninteractive apt-get "$@"
}

# _dots_pkg_items: sets DOTS_ITEMS to kind:name entries for this OS, in
# install order (system packages first, so mise builds find their libraries).
_dots_pkg_items() {
  local kind var p words
  DOTS_ITEMS=()
  case $DOTS_OS in
    ubuntu) set -- apt:APT snap:SNAP mise:MISE ;;
    macos) set -- brew:BREW cask:CASK mise:MISE ;;
    *) return 0 ;;
  esac
  for kind in "$@"; do
    var=${kind#*:}
    _dots_words words "${!var:-}"
    for p in ${words[@]+"${words[@]}"}; do
      DOTS_ITEMS+=("${kind%%:*}:$p")
    done
  done
}

_dots_item_installed() { # KIND:NAME
  local name=${1#*:}
  case ${1%%:*} in
    apt) _dots_apt_installed "$name" ;;
    snap) _dots_snap_installed "$name" ;;
    brew) _dots_brew_installed formula "$name" ;;
    cask) _dots_brew_installed cask "$name" ;;
    mise) _dots_mise_installed "${name%%@*}" ;;
  esac
}

_dots_item_version() { # KIND:NAME
  local name=${1#*:}
  case ${1%%:*} in
    apt) dpkg-query -W -f='${Version}\n' "$name" 2>/dev/null ;;
    snap) snap list "$name" 2>/dev/null | awk 'NR == 2 {print $2}' ;;
    brew) brew list --formula --versions "$name" | awk '{print $2}' ;;
    cask) brew list --cask --versions "$name" | awk '{print $2}' ;;
    mise) mise ls --global --installed "${name%%@*}" 2>/dev/null | awk 'NR == 1 {print $2}' ;;
  esac
}

# --- status ------------------------------------------------------------------

# Exit 0 when every package is installed. Prints the version when the app
# has a single package.
dots_default_status() {
  local item
  if ! dots_has_pkg_data; then
    log_error "no package data for $DOTS_OS and no status check"
    return 2
  fi
  _dots_pkg_items
  for item in "${DOTS_ITEMS[@]}"; do
    _dots_item_installed "$item" || return 1
  done
  if [ "${#DOTS_ITEMS[@]}" -eq 1 ]; then _dots_item_version "${DOTS_ITEMS[0]}" || true; fi
  return 0
}

# --- install -----------------------------------------------------------------

# Installs only the packages that are missing. No package data: nothing to do.
dots_default_install() {
  local item name apt=() brew=() cask=() snaps=() tools=() classic=()
  _dots_pkg_items
  for item in ${DOTS_ITEMS[@]+"${DOTS_ITEMS[@]}"}; do
    if _dots_item_installed "$item"; then continue; fi
    name=${item#*:}
    case ${item%%:*} in
      apt) apt+=("$name") ;;
      snap) snaps+=("$name") ;;
      brew) brew+=("$name") ;;
      cask) cask+=("$name") ;;
      mise) tools+=("$name") ;;
    esac
  done
  if [ "${SNAP_CLASSIC:-false}" = true ]; then classic=(--classic); fi
  if [ "${#apt[@]}" -gt 0 ]; then _dots_apt install -y "${apt[@]}"; fi
  for name in ${snaps[@]+"${snaps[@]}"}; do
    if [ "${DOTS_DRY_RUN:-false}" != true ]; then dots_require snap; fi
    run sudo snap install "$name" ${classic[@]+"${classic[@]}"}
  done
  if [ "${#brew[@]}" -gt 0 ]; then run brew install "${brew[@]}"; fi
  if [ "${#cask[@]}" -gt 0 ]; then run brew install --cask "${cask[@]}"; fi
  for name in ${tools[@]+"${tools[@]}"}; do
    if [ "${DOTS_DRY_RUN:-false}" != true ]; then dots_require mise; fi
    run mise use -g "$name"
  done
  return 0
}

# --- update ------------------------------------------------------------------

# Upgrades only this app's own packages, and only when an upgrade exists.
# Never upgrades the whole system.
dots_default_update() {
  local item name out apt=() brew=() cask=()
  _dots_pkg_items
  for item in ${DOTS_ITEMS[@]+"${DOTS_ITEMS[@]}"}; do
    name=${item#*:}
    case ${item%%:*} in
      apt) apt+=("$name") ;;
      brew) brew+=("$name") ;;
      cask) cask+=("$name") ;;
      snap)
        out=$(snap refresh --list 2>/dev/null | awk 'NR > 1 {print $1}') || true
        if printf '%s\n' "$out" | grep -Fx "$name" >/dev/null; then run sudo snap refresh "$name"; fi
        ;;
      mise)
        out=$(mise outdated --json "${name%%@*}" 2>/dev/null) || true
        # `mise use` keeps an installed version that still matches (lts, 10);
        # `mise upgrade` installs the newest one within that range.
        if printf '%s' "$out" | grep "\"${name%%@*}\"" >/dev/null; then run mise upgrade "${name%%@*}"; fi
        ;;
    esac
  done
  if [ "${#apt[@]}" -gt 0 ]; then
    out=$(apt-get -s install --only-upgrade "${apt[@]}" 2>/dev/null) || true
    if printf '%s\n' "$out" | grep '^Inst ' >/dev/null; then
      _dots_apt install --only-upgrade -y "${apt[@]}"
    fi
  fi
  if [ "${#brew[@]}" -gt 0 ]; then
    out=$(brew outdated --formula --quiet "${brew[@]}" 2>/dev/null) || true
    if [ -n "$out" ]; then run brew upgrade --formula "${brew[@]}"; fi
  fi
  if [ "${#cask[@]}" -gt 0 ]; then
    out=$(brew outdated --cask --quiet "${cask[@]}" 2>/dev/null) || true
    if [ -n "$out" ]; then run brew upgrade --cask "${cask[@]}"; fi
  fi
  return 0
}

# --- delete ------------------------------------------------------------------

# Removes the app's configs, then uninstalls its packages (mise tools first,
# system packages last).
dots_default_delete() {
  local item name i apt=() brew=() cask=()
  dots_unlink_app "$DOTS_APP"
  _dots_pkg_items
  i=$((${#DOTS_ITEMS[@]} - 1))
  while [ "$i" -ge 0 ]; do
    item=${DOTS_ITEMS[$i]}
    i=$((i - 1))
    if ! _dots_item_installed "$item"; then continue; fi
    name=${item#*:}
    case ${item%%:*} in
      apt) apt+=("$name") ;;
      brew) brew+=("$name") ;;
      cask) cask+=("$name") ;;
      snap) run sudo snap remove "$name" ;;
      mise) run mise unuse -g --yes "${name%%@*}" ;;  # dots already decided; no mise prompt
    esac
  done
  if [ "${#apt[@]}" -gt 0 ]; then _dots_apt remove -y "${apt[@]}"; fi
  if [ "${#brew[@]}" -gt 0 ]; then run brew uninstall --formula "${brew[@]}"; fi
  if [ "${#cask[@]}" -gt 0 ]; then run brew uninstall --cask "${cask[@]}"; fi
  return 0
}

# --- bootstrap ---------------------------------------------------------------

# An apt source changed, so the lists need one apt-get update. The flag lives
# in the state folder until an update succeeds, so a run that stops in
# between still refreshes next time. Dry-run keeps it in the run folder.
dots_apt_pending_file() {
  if [ "${DOTS_DRY_RUN:-false}" = true ]; then
    printf '%s/apt-update-pending' "$DOTS_RUN_DIR"
  else
    printf '%s/apt-update-pending' "$DOTS_STATE"
  fi
}

_dots_mark_apt_changed() {
  mkdir -p "$(dirname "$(dots_apt_pending_file)")"
  : >"$(dots_apt_pending_file)"
}

# _dots_install_root_file SRC DEST: root-owned copy with mode 644, only if
# the content differs. Returns 0 if it changed something.
_dots_install_root_file() {
  if [ -f "$2" ] && cmp -s "$1" "$2"; then return 1; fi
  if [ ! -d "$(dirname "$2")" ]; then run sudo install -d -m 755 "$(dirname "$2")"; fi
  run sudo install -m 644 "$1" "$2"
  return 0
}

_dots_apt_keyring() { printf '%s/%s.gpg' "$DOTS_APT_KEYRINGS" "$DOTS_APP"; }

_dots_bootstrap_apt_key() {
  local tmpd keyring rc=0
  keyring=$(_dots_apt_keyring)
  tmpd=$(mktemp -d "${TMPDIR:-/tmp}/dots-key.XXXXXX")
  if ! _dots_download "$APT_KEY" "$tmpd/key"; then
    rm -rf "$tmpd"
    log_error "apt key download failed: $APT_KEY"
    return 1
  fi
  if grep 'BEGIN PGP' "$tmpd/key" >/dev/null 2>&1; then
    gpg --batch --quiet --homedir "$tmpd" --dearmor <"$tmpd/key" >"$tmpd/key.gpg" || rc=$?
  else
    cp "$tmpd/key" "$tmpd/key.gpg"
  fi
  if [ "$rc" -eq 0 ] && _dots_install_root_file "$tmpd/key.gpg" "$keyring"; then
    _dots_mark_apt_changed
    dots_detail "apt key added"
  fi
  rm -rf "$tmpd"
  return "$rc"
}

_dots_bootstrap_apt_repo() {
  local tmp line arch
  arch=$(dpkg --print-architecture 2>/dev/null || echo amd64)
  _dots_replace line "$APT_REPO" '%KEY%' "$(_dots_apt_keyring)"
  _dots_replace line "$line" '%ARCH%' "$arch"
  tmp=$(mktemp "${TMPDIR:-/tmp}/dots-repo.XXXXXX")
  printf '%s\n' "$line" >"$tmp"
  if _dots_install_root_file "$tmp" "$DOTS_APT_SOURCES/$DOTS_APP.list"; then
    _dots_mark_apt_changed
    dots_detail "apt source added"
  fi
  rm -f "$tmp"
}

# Writes APT_KEY / APT_REPO / BREW_TAP only if their content differs.
dots_default_bootstrap() {
  case $DOTS_OS in
    ubuntu)
      if [ -n "${APT_KEY:-}" ]; then _dots_bootstrap_apt_key; fi
      if [ -n "${APT_REPO:-}" ]; then _dots_bootstrap_apt_repo; fi
      ;;
    macos)
      if [ -n "${BREW_TAP:-}" ] && ! brew tap | grep -Fx "$BREW_TAP" >/dev/null; then
        run brew tap "$BREW_TAP"
      fi
      ;;
  esac
  return 0
}

# --- system bootstrap (engine process) ----------------------------------------

# Pinned Homebrew installer (Homebrew publishes no checksum).
DOTS_BREW_INSTALL_URL=https://raw.githubusercontent.com/Homebrew/install/e09ddecb4d4f4a3e776c00c62e010276133d1eed/install.sh
DOTS_BREW_INSTALL_SHA256=34090c61925f5d5c4caca7f1f7089efac33056b1603b4d62b4671d8d22f28fb3

# dots_brew_path: puts an installed Homebrew on PATH.
dots_brew_path() {
  local b
  has brew && return 0
  for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do
    if [ -x "$b" ]; then
      PATH="$(dirname "$b"):$PATH"
      export PATH
      return 0
    fi
  done
  return 1
}

# _dots_apt_lists_empty: true on a fresh system that never ran apt-get update.
_dots_apt_lists_empty() {
  ! compgen -G '/var/lib/apt/lists/*_Packages*' >/dev/null
}

# dots_system_bootstrap: makes the package manager ready.
# Sets DOTS_APT_UPDATED=true when it already refreshed the apt lists.
# shellcheck disable=SC2034  # DOTS_APT_UPDATED is read by lib/phases.sh
dots_system_bootstrap() {
  local p missing=()
  DOTS_APT_UPDATED=false
  case $DOTS_OS in
    macos)
      if ! xcode-select -p >/dev/null 2>&1; then
        run xcode-select --install
        if [ "${DOTS_DRY_RUN:-false}" != true ]; then
          log_error "finish installing the Xcode command-line tools, then run dots again"
          return 1
        fi
      fi
      if ! dots_brew_path; then
        log_info "installing Homebrew"
        if [ "${DOTS_YES:-false}" = true ]; then export NONINTERACTIVE=1; fi
        dots_run_script "$DOTS_BREW_INSTALL_URL" "$DOTS_BREW_INSTALL_SHA256" || return 1
        if [ "${DOTS_DRY_RUN:-false}" != true ]; then
          dots_brew_path || { log_error "Homebrew installed but brew is not found"; return 1; }
        fi
      fi
      ;;
    ubuntu)
      for p in ca-certificates curl gpg; do
        _dots_apt_installed "$p" || missing+=("$p")
      done
      if [ "${#missing[@]}" -gt 0 ]; then
        _dots_apt update || return 1
        _dots_apt install -y "${missing[@]}" || return 1
        DOTS_APT_UPDATED=true
      fi
      ;;
  esac
  dots_link_self
}

# dots_link_self: links ~/.local/bin/dots to this repo's bin/dots.
dots_link_self() {
  local link="$HOME/.local/bin/dots" target="$DOTS_ROOT/bin/dots"
  if [ -L "$link" ] && [ "$(readlink "$link")" = "$target" ]; then return 0; fi
  if [ -e "$link" ] && [ ! -L "$link" ]; then
    log_warn "$link exists and is not a link; left alone"
    return 0
  fi
  run mkdir -p "$(dirname "$link")"
  run ln -sfn "$target" "$link"
}
