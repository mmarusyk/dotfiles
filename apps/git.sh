#!/usr/bin/env bash
# git, with ~/.gitconfig rendered from configs/git/.gitconfig.tmpl
# (DOTS_NAME and DOTS_EMAIL).
# shellcheck disable=SC2034  # app data, read by the engine
DEPENDS=(core)
APT="git"
BREW="git"
