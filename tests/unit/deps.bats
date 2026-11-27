#!/usr/bin/env bats
# DEPENDS expansion, ordering and cycle detection.

setup() {
  load helpers
  setup_dots
  app a 'DEPENDS=(b)'
  app b 'DEPENDS=(c)'
  app c ''
  app d ''
}

order() { # TARGETS...
  dots_sh 'DOTS_TARGETS=('"$*"'); dots_expand_deps && dots_sort && echo "${DOTS_ORDER[*]}"'
}

@test "missing dependencies are added with a warning, dependencies first" {
  run order a
  [ "$status" -eq 0 ]
  [[ $output == *"adding b (needed by a)"* ]]
  [[ $output == *"adding c (needed by b)"* ]]
  [ "${lines[${#lines[@]}-1]}" = "c b a" ]
}

@test "independent apps keep their order" {
  run order d c
  [ "$output" = "d c" ]
}

@test "an app already in the list is not added twice" {
  run order c a b
  [ "${lines[${#lines[@]}-1]}" = "c b a" ]
  [[ $output != *adding* ]]
}

@test "sorting alone ignores dependencies outside the list" {
  run dots_sh 'DOTS_TARGETS=(a d); dots_sort && echo "${DOTS_ORDER[*]}"'
  [ "$output" = "a d" ]
}

@test "a cycle is an error that names the cycle" {
  app c 'DEPENDS=(a)'
  run order a
  [ "$status" -eq 1 ]
  [[ $output == *"dependency cycle: a → b → c → a"* ]]
}

@test "an unknown dependency is an error" {
  app d 'DEPENDS=(ghost)'
  run order d
  [ "$status" -eq 1 ]
  [[ $output == *"d depends on unknown app 'ghost'"* ]]
}

@test "delete order is the reverse of the dependency order" {
  run dots_sh 'DOTS_COMMAND=delete; DOTS_TARGETS=(a b c); dots_sort && dots_run_order | tr "\n" " "'
  [ "$output" = "a b c " ]
}
