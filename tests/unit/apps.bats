#!/usr/bin/env bats
# The repo's own apps follow the contract on both OSes: each has a status
# check or package data, its DEPENDS name real apps, and there is no cycle.

setup() {
  load helpers
  setup_dots
  export DOTS_ROOT="$DOTS_REPO"
}

check_contract() {
  dots_sh 'bad=""
    for app in $(dots_all_apps); do
      dots_meta_load "$app"
      [ "$(dots_meta "$app" contract)" = yes ] || bad+=" $app:no-status"
      for dep in $(dots_meta "$app" deps); do
        dots_app_exists "$dep" || bad+=" $app:unknown-dep-$dep"
      done
    done
    DOTS_TARGETS=($(dots_all_apps))
    dots_sort || bad+=" cycle"
    echo "bad:${bad}"'
}

@test "every app follows the contract on ubuntu" {
  run check_contract
  [ "$status" -eq 0 ]
  [ "${lines[${#lines[@]}-1]}" = "bad:" ]
}

@test "every app follows the contract on macos" {
  DOTS_OS=macos run check_contract
  [ "$status" -eq 0 ]
  [ "${lines[${#lines[@]}-1]}" = "bad:" ]
}

@test "every app in the default profile is supported on both OSes" {
  for os in ubuntu macos; do
    for app in $(. "$DOTS_ROOT/profiles/default.sh"; echo "${PROFILE[@]}"); do
      DOTS_OS=$os run runner "$app" _info
      [[ $output == *"supported=yes"* ]] || { echo "$app not supported on $os"; false; }
    done
  done
}

@test "the default profile names only real apps" {
  run dots_sh '. "$DOTS_ROOT/profiles/default.sh"; for a in "${PROFILE[@]}"; do dots_app_exists "$a" || echo "missing $a"; done'
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "the git app opts out of being configured as a dependency" {
  run runner git _info
  [ "$status" -eq 0 ]
  [[ $output == *"configure_as_dep=false"* ]]
}
