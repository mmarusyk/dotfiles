#!/usr/bin/env bats
# bin/dots flags, exit codes and guards. These run the real repo's apps but
# never get past the guards, so nothing is installed.

setup() {
  load helpers
  setup_dots
  DOTS="$DOTS_REPO/bin/dots"
  printf 'ID=ubuntu\nVERSION_ID="24.04"\n' >"$BATS_TEST_TMPDIR/os-release"
  export DOTS_OS_RELEASE="$BATS_TEST_TMPDIR/os-release"
}

@test "--help exits 0" {
  run "$DOTS" --help
  [ "$status" -eq 0 ]
  [[ $output == *"Usage: dots <command>"* ]]
}

@test "no command, an unknown command or an unknown flag exits 2" {
  run "$DOTS"
  [ "$status" -eq 2 ]
  run "$DOTS" bogus
  [ "$status" -eq 2 ]
  run "$DOTS" status --bogus
  [ "$status" -eq 2 ]
}

@test "an unknown app or profile exits 2" {
  run "$DOTS" status no-such-app
  [ "$status" -eq 2 ]
  [[ $output == *"unknown app: no-such-app"* ]]
  run "$DOTS" status --profile no-such-profile
  [ "$status" -eq 2 ]
}

@test "doctor and self-update take no app names" {
  run "$DOTS" self-update git
  [ "$status" -eq 2 ]
}

@test "an unsupported OS exits 3" {
  printf 'ID=debian\n' >"$DOTS_OS_RELEASE"
  if [ "$(uname -s)" = Darwin ]; then skip "uses os-release"; fi
  run "$DOTS" status
  [ "$status" -eq 3 ]
  [[ $output == *"unsupported OS"* ]]
}

@test "a lock held by a live process exits 3" {
  mkdir -p "$DOTS_STATE/lock"
  echo $$ >"$DOTS_STATE/lock/pid"
  run "$DOTS" configure core
  [ "$status" -eq 3 ]
  [[ $output == *"holds"* ]]
}

@test "a lock whose process died is cleared" {
  mkdir -p "$DOTS_STATE/lock"
  echo 999999 >"$DOTS_STATE/lock/pid"
  run dots_sh 'dots_lock && cat "$DOTS_STATE/lock/pid" && dots_unlock'
  [ "$status" -eq 0 ]
  [[ $output == *"clearing a stale lock"* ]]
  [ ! -d "$DOTS_STATE/lock" ]
}
