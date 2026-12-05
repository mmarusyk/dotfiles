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

needed_by() { # TARGETS... ; prints "app=needers" for each of a b c d e
  dots_sh 'DOTS_TARGETS=('"$*"'); dots_expand_deps 2>/dev/null; for x in a b c d e; do printf "%s=%s\n" "$x" "$(dots_needed_by $x)"; done'
}

@test "an added dependency records the app that needed it" {
  run needed_by a
  [ "$status" -eq 0 ]
  [ "$output" = $'a=\nb=a\nc=b\nd=\ne=' ]
}

@test "a transitive dependency records its direct parent" {
  run needed_by a
  [ "$status" -eq 0 ]
  [[ $output == *$'\nc=b\n'* ]]
}

@test "a dependency added by two apps records both, in order" {
  app e 'DEPENDS=(c)'
  run needed_by e b
  [ "$status" -eq 0 ]
  [[ $output == *$'\nc=e, b\n'* ]]
}

@test "an app named by the owner records no needer, even when another app needs it" {
  run needed_by a b
  [ "$status" -eq 0 ]
  [ "$output" = $'a=\nb=\nc=b\nd=\ne=' ]
}
