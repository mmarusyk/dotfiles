#!/usr/bin/env bash
# git, with ~/.gitconfig rendered from configs/git/.gitconfig.tmpl
# (DOTS_NAME and DOTS_EMAIL).
# shellcheck disable=SC2034  # app data, read by the engine
DEPENDS=(core)
CONFIGURE_AS_DEPENDENCY=false
APT="git"
BREW="git"

# A name or email not set in the environment or .env comes from the global git
# config, so an existing setup is not asked for again. Nothing is saved to .env.
app_configure() {
  local name='' email=''
  if command -v git >/dev/null 2>&1; then
    name=$(git config --global user.name 2>/dev/null) || name=''
    email=$(git config --global user.email 2>/dev/null) || email=''
  fi
  _dots_env_set DOTS_NAME "$name"
  _dots_env_set DOTS_EMAIL "$email"
  dots_next
}
