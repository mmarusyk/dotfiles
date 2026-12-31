#!/usr/bin/env bash
# Create an ECDSA P-521 key once. Let OpenSSH handle the passphrase directly.
# shellcheck disable=SC2034  # app data, read by the engine
PROTECTED=true
APT="openssh-client"   # ubuntu; macOS ships ssh-keygen

SSH_KEY="$HOME/.ssh/id_ecdsa"

app_status() {
  has ssh-keygen || return 1
  [ -f "$SSH_KEY" ] || return 1
  echo ecdsa
}

app_install() {
  dots_next
  if [ -f "$SSH_KEY" ]; then return 0; fi
  if [ -e "$SSH_KEY.pub" ] || [ -L "$SSH_KEY.pub" ] || [ -L "$SSH_KEY" ]; then
    log_error "refusing to overwrite an existing SSH key file or symlink at $SSH_KEY or $SSH_KEY.pub"
    return 1
  fi
  dots_env DOTS_EMAIL "Email for the SSH key comment"
  # Without a terminal or askpass, ssh-keygen can silently use an empty passphrase.
  if [ "${DOTS_DRY_RUN:-false}" != true ] && [ ! -t 0 ] &&
    { [ "${SSH_ASKPASS_REQUIRE:-}" != force ] || [ ! -x "${SSH_ASKPASS:-}" ]; }; then
    log_error "run dots install ssh in a terminal or set SSH_ASKPASS_REQUIRE=force and SSH_ASKPASS to an executable helper"
    return 1
  fi
  if [ ! -d "$HOME/.ssh" ]; then
    run mkdir -p "$HOME/.ssh"
    run chmod 700 "$HOME/.ssh"
  fi
  run ssh-keygen -q -t ecdsa -b 521 -a 200 -C "$DOTS_EMAIL" -f "$SSH_KEY"
  # OpenSSH can treat a failed askpass helper as an empty response.
  if [ "${DOTS_DRY_RUN:-false}" != true ] && [ "${SSH_ASKPASS_REQUIRE:-}" = force ] &&
    ssh-keygen -y -P '' -f "$SSH_KEY" >/dev/null 2>&1; then
    app_delete
    log_error "SSH_ASKPASS supplied no passphrase. Moved the unencrypted pair to backups. Fix the helper and retry."
    return 1
  fi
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
