#!/usr/bin/env bats
# Command resolver chain, dots_next, isolation and app metadata.

setup() {
  load helpers
  setup_dots
  mkdir -p "$DOTS_ROOT/apps/demo/ubuntu"
  printf 'echo os\ndots_next\n' >"$DOTS_ROOT/apps/demo/ubuntu/install.sh"
  printf 'echo app\ndots_next\n' >"$DOTS_ROOT/apps/demo/install.sh"
  app demo 'app_install() { echo func; dots_next; }'
}

@test "first match wins and dots_next walks down every level" {
  run runner demo install
  [ "$status" -eq 0 ]
  [ "$output" = $'os\napp\nfunc' ]
}

@test "the OS level only applies on its own OS" {
  DOTS_OS=macos run runner demo install
  [ "$output" = $'app\nfunc' ]
}

@test "the function level is used when there are no command files" {
  rm -r "$DOTS_ROOT/apps/demo"
  run runner demo install
  [ "$output" = func ]
}

@test "the engine default runs last: no package data means nothing to install" {
  app plain ''
  run runner plain install
  [ "$status" -eq 0 ]
  [ "$(changes)" -eq 0 ]
}

@test "the default status without package data is an error" {
  app plain ''
  run runner plain status
  [ "$status" -eq 2 ]
  [[ $output == *"no package data"* ]]
}

@test "set -e stops a command file at the first failure" {
  printf 'false\necho after\n' >"$DOTS_ROOT/apps/demo/ubuntu/install.sh"
  run runner demo install
  [ "$status" -ne 0 ]
  [[ $output != *after* ]]
}

@test "set -e still works inside a function the engine calls" {
  app demo 'app_install() { false; echo after; }'
  rm -r "$DOTS_ROOT/apps/demo"
  run runner demo install
  [ "$status" -ne 0 ]
  [[ $output != *after* ]]
}

@test "scripts see the DOTS_ variables and the app data" {
  app demo 'APT="pkg-a pkg-b"'
  printf 'echo "$DOTS_APP $DOTS_OS $APT"\n' >"$DOTS_ROOT/apps/demo/ubuntu/install.sh"
  run runner demo install
  [ "$output" = "demo ubuntu pkg-a pkg-b" ]
}

@test "apps run isolated: data from one app does not leak into the next" {
  app one 'APT=one-pkg; app_status() { echo "${LEAK:-none}"; }; LEAK=set'
  app two 'app_status() { echo "${APT:-none} ${LEAK:-none}"; }'
  run runner two status
  [ "$output" = "none none" ]
}

@test "app data never comes from the environment" {
  app plain ''
  SNAP=/snap/code/1 APT=leaked MISE=leaked run runner plain _info
  [[ $output == *"supported=no"* ]]
  [[ $output == *"contract=no"* ]]
}

@test "_info reports deps, protected, configure_as_dep, supported and contract" {
  app full 'DEPENDS=(a b); PROTECTED=true; APT=x'
  run runner full _info
  [ "$output" = $'deps=a b\nprotected=true\nconfigure_as_dep=true\nsupported=yes\ncontract=yes' ]

  app bare ''
  run runner bare _info
  [ "$output" = $'deps=\nprotected=false\nconfigure_as_dep=true\nsupported=no\ncontract=no' ]

  app macos_only 'BREW=x'
  run runner macos_only _info
  [[ $output == *"supported=no"* ]]
  [[ $output == *"contract=yes"* ]]
}

@test "_info reports an app that opts out of configure as a dependency" {
  app quiet 'CONFIGURE_AS_DEPENDENCY=false; APT=x'
  run runner quiet _info
  [[ $output == *"configure_as_dep=false"* ]]
}

@test "the configure-as-dependency choice never comes from the environment" {
  app plain 'APT=x'
  CONFIGURE_AS_DEPENDENCY=false run runner plain _info
  [[ $output == *"configure_as_dep=true"* ]]
}

@test "the configure-as-dependency choice does not leak from one app to the next" {
  app quiet 'CONFIGURE_AS_DEPENDENCY=false; APT=x'
  app plain 'APT=y'
  run runner quiet _info
  run runner plain _info
  [[ $output == *"configure_as_dep=true"* ]]
}
