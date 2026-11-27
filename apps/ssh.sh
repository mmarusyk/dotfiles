#!/usr/bin/env bash
# An ed25519 SSH key, created once with DOTS_EMAIL as its comment and no
# passphrase. Delete moves the keys to the backups folder; never rm.
# shellcheck disable=SC2034  # app data, read by the engine
PROTECTED=true
APT="openssh-client"   # ubuntu; macOS ships ssh-keygen

SSH_KEY="$HOME/.ssh/id_ed25519"

app_status() {
  has ssh-keygen || return 1
  [ -f "$SSH_KEY" ] || return 1
  echo ed25519
}

app_install() {
  dots_next
  if [ -f "$SSH_KEY" ]; then return 0; fi
  dots_env DOTS_EMAIL "Email for the SSH key comment"
  if [ ! -d "$HOME/.ssh" ]; then
    run mkdir -p "$HOME/.ssh"
    run chmod 700 "$HOME/.ssh"
  fi
  run ssh-keygen -q -t ed25519 -N "" -C "$DOTS_EMAIL" -f "$SSH_KEY"
  dots_detail "created ~/.ssh/${SSH_KEY##*/}"
}

app_delete() {
  local dest="$DOTS_STATE/backups/$DOTS_RUN_ID/.ssh" f
  for f in "$SSH_KEY" "$SSH_KEY.pub"; do
    if [ -e "$f" ]; then
      run mkdir -p "$dest"
      run mv "$f" "$dest/"
    fi
  done
  dots_detail "keys moved to $dest"
}
