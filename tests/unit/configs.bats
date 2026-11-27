#!/usr/bin/env bats
# Config resolver: OS overrides, file by file.

setup() {
  load helpers
  setup_dots
  C="$DOTS_ROOT/configs/demo"
  mkdir -p "$C/ubuntu" "$C/macos" "$C/.config/ubuntu"
  echo base >"$C/.a"
  echo base >"$C/.b"
  echo ubuntu >"$C/ubuntu/.b"
  echo macos >"$C/macos/.c"
  echo nested >"$C/.config/ubuntu/x"
}

list_configs() {
  dots_sh 'dots_config_files demo
    i=0
    while [ "$i" -lt "${#DOTS_CFG_TARGETS[@]}" ]; do
      printf "%s=%s\n" "${DOTS_CFG_TARGETS[$i]}" "${DOTS_CFG_SOURCES[$i]#"$DOTS_ROOT"/configs/demo/}"
      i=$((i + 1))
    done' | LC_ALL=C sort
}

@test "an OS file beats the base file of the same path; others stay" {
  run list_configs
  [ "$status" -eq 0 ]
  [ "$output" = $'.a=.a\n.b=ubuntu/.b\n.config/ubuntu/x=.config/ubuntu/x' ]
}

@test "the other OS folder is never used" {
  DOTS_OS=macos run list_configs
  [ "$output" = $'.a=.a\n.b=.b\n.c=macos/.c\n.config/ubuntu/x=.config/ubuntu/x' ]
}

@test ".tmpl is dropped from the target, and overrides match by target" {
  echo '{{X}}' >"$C/.g.tmpl"
  echo plain >"$C/ubuntu/.g"
  run list_configs
  [[ $output == *".g=ubuntu/.g"* ]]
  [[ $output != *".g.tmpl"* ]]
  DOTS_OS=macos run list_configs
  [[ $output == *".g=.g.tmpl"* ]]
}

@test "an app without configs has none" {
  run dots_sh 'dots_config_files nothing; echo "${#DOTS_CFG_TARGETS[@]}"'
  [ "$output" = 0 ]
}
