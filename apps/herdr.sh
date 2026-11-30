#!/usr/bin/env bash
# herdr, the terminal workspace manager, managed by mise, with the plugins in
# HERDR_PLUGINS and ~/.config/herdr/config.toml. A plugin's build step checks
# its release binary against the checksum the project publishes.
# shellcheck disable=SC2034  # app data, read by the engine
DEPENDS=(mise git)
MISE="herdr@latest"

# One "PLUGIN_ID GITHUB_REPO" entry per plugin. The id is the plugin_id that
# `herdr plugin list` reports and the prefix of its actions in config.toml.
HERDR_PLUGINS=(
  "chmarax.gitview ChmaraX/herdr-gitview"
)

_herdr() { mise x -- herdr "$@"; }

# _herdr_plugin_commit ID: prints the installed plugin's commit; fails when it is missing.
_herdr_plugin_commit() {
  local out re
  out=$(_herdr plugin list --plugin "$1" --json 2>/dev/null) || return 1
  re='"resolved_commit":"([0-9a-f]+)"'
  [[ $out =~ $re ]] || return 1
  printf '%s' "${BASH_REMATCH[1]}"
}

# Plugins install in configure, like VS Code extensions, so a plugin added to
# HERDR_PLUGINS installs with `dots configure herdr` and status tracks herdr alone.
app_configure() {
  local p id repo
  dots_next
  for p in "${HERDR_PLUGINS[@]}"; do
    id=${p%% *} repo=${p#* }
    if _herdr_plugin_commit "$id" >/dev/null; then continue; fi
    run mise x -- herdr plugin install --yes "$repo"
    dots_detail "plugin $id"
  done
}

app_update() {
  local p id repo installed latest
  dots_next
  for p in "${HERDR_PLUGINS[@]}"; do
    id=${p%% *} repo=${p#* }
    installed=$(_herdr_plugin_commit "$id") || installed=''
    latest=$(git ls-remote "https://github.com/$repo" HEAD 2>/dev/null | awk '{print $1}') || latest=''
    if [ -n "$installed" ] && [ -n "$latest" ] && [ "$installed" != "$latest" ]; then
      run mise x -- herdr plugin update --yes "$id"
      dots_detail "plugin $id ${installed:0:7} → ${latest:0:7}"
    fi
  done
}

app_delete() {
  local p id
  for p in "${HERDR_PLUGINS[@]}"; do
    id=${p%% *}
    if _herdr_plugin_commit "$id" >/dev/null; then
      run mise x -- herdr plugin uninstall "$id"
    fi
  done
  dots_next
}
