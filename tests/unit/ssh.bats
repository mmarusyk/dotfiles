#!/usr/bin/env bats

setup() {
  load helpers
  setup_dots
  cp "$DOTS_REPO/apps/ssh.sh" "$DOTS_ROOT/apps/"
  export DOTS_OS=macos DOTS_EMAIL=ada@example.com
  unset SSH_ASKPASS SSH_ASKPASS_REQUIRE
  mkdir "$BATS_TEST_TMPDIR/bin"
  PATH="$BATS_TEST_TMPDIR/bin:$PATH"
  printf '#!/bin/sh\nexit 99\n' >"$BATS_TEST_TMPDIR/bin/ssh-keygen"
  chmod +x "$BATS_TEST_TMPDIR/bin/ssh-keygen"
  key="$HOME/.ssh/id_ecdsa"
}

@test "SSH previews P-521 with 200 rounds and leaves passphrase entry to OpenSSH" {
  DOTS_DRY_RUN=true run runner ssh install
  [ "$status" -eq 0 ]
  [[ $output == *"ssh-keygen -q -t ecdsa -b 521 -a 200 -C $DOTS_EMAIL -f $key"* ]]
  [[ $output != *"-N"* ]]
  [ ! -e "$HOME/.ssh" ]
}

@test "SSH refuses unattended generation without a passphrase helper even with --yes" {
  run runner ssh install </dev/null
  [ "$status" -eq 1 ]
  [[ $output == *"SSH_ASKPASS"* ]]
  [ "$(changes)" -eq 0 ]
}

@test "SSH backs up a new unencrypted pair if askpass fails" {
  cat >"$BATS_TEST_TMPDIR/bin/ssh-keygen" <<'STUB'
#!/bin/sh
case "$1" in
  -q) touch "$HOME/.ssh/id_ecdsa" "$HOME/.ssh/id_ecdsa.pub" ;;
  -y) [ "$2" = -P ] && [ -z "$3" ] ;;
esac
STUB
  SSH_ASKPASS_REQUIRE=force SSH_ASKPASS=/bin/sh run runner ssh install </dev/null
  [ "$status" -eq 1 ]
  [[ $output == *"SSH_ASKPASS supplied no passphrase"* ]]
  [ ! -e "$key" ]
  [ ! -e "$key.pub" ]
  [ -f "$DOTS_STATE/backups/$DOTS_RUN_ID/.ssh/id_ecdsa" ]
}

@test "SSH leaves an orphaned public key alone" {
  mkdir "$HOME/.ssh"
  echo public >"$key.pub"
  DOTS_DRY_RUN=true run runner ssh install
  [ "$status" -eq 1 ]
  [[ $output == *"refusing to overwrite"* ]]
  [ "$(changes)" -eq 0 ]
}

@test "SSH reuses ECDSA keys and backs up only that pair on delete" {
  mkdir "$HOME/.ssh"
  touch "$HOME/.ssh/id_ed25519" "$HOME/.ssh/id_ed25519.pub"
  run runner ssh status
  [ "$status" -eq 1 ]
  touch "$key" "$key.pub"
  runner ssh install
  [ "$(changes)" -eq 0 ]
  [ "$(runner ssh status)" = ecdsa ]
  runner ssh delete
  dest="$DOTS_STATE/backups/$DOTS_RUN_ID/.ssh"
  [ -f "$dest/id_ecdsa" ]
  [ -f "$dest/id_ecdsa.pub" ]
  [ -f "$HOME/.ssh/id_ed25519" ]
  [ -f "$HOME/.ssh/id_ed25519.pub" ]
  run runner ssh status
  [ "$status" -eq 1 ]
}
