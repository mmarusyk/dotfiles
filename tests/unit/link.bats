#!/usr/bin/env bats
# Config linker: each placement rule, records, delete and status.

setup() {
  load helpers
  setup_dots
  app demo ''
  C="$DOTS_ROOT/configs/demo"
  mkdir -p "$C/.config/tool"
  echo rc >"$C/.demorc"
  echo nested >"$C/.config/tool/conf"
  RECORDS="$DOTS_STATE/links/demo.list"
}

configure() { runner demo configure </dev/null; }
config_status() { runner demo _configstatus </dev/null; }

@test "missing targets are linked, parents created, and recorded" {
  run configure
  [ "$status" -eq 0 ]
  [ "$(readlink "$HOME/.demorc")" = "$C/.demorc" ]
  [ "$(readlink "$HOME/.config/tool/conf")" = "$C/.config/tool/conf" ]
  [ "$(wc -l <"$RECORDS" | tr -d ' ')" -eq 2 ]
}

@test "a second run changes nothing" {
  configure
  reset_changes
  run configure
  [ "$status" -eq 0 ]
  [ "$(changes)" -eq 0 ]
}

@test "a different file is moved to backups after --yes, then linked" {
  echo mine >"$HOME/.demorc"
  run configure
  [ "$status" -eq 0 ]
  [ "$(readlink "$HOME/.demorc")" = "$C/.demorc" ]
  [ "$(cat "$DOTS_STATE/backups/run1/.demorc")" = mine ]
}

@test "a different file without --yes and without a terminal fails with a hint" {
  echo mine >"$HOME/.demorc"
  DOTS_YES=false run configure
  [ "$status" -eq 1 ]
  [[ $output == *"use --yes"* ]]
  [ "$(cat "$HOME/.demorc")" = mine ]
}

@test "a file with identical content is replaced without asking" {
  echo rc >"$HOME/.demorc"
  DOTS_YES=false run configure
  [ "$status" -eq 0 ]
  [ -L "$HOME/.demorc" ]
}

@test "our own link is replaced without asking when the source moves" {
  configure
  mkdir -p "$C/ubuntu"
  echo ubuntu-rc >"$C/ubuntu/.demorc"
  DOTS_YES=false run configure
  [ "$status" -eq 0 ]
  [ "$(readlink "$HOME/.demorc")" = "$C/ubuntu/.demorc" ]
  [ ! -e "$DOTS_STATE/backups/run1/.demorc" ]
}

@test "templates are rendered as copies with plain substitution" {
  printf 'name = {{DOTS_NAME}}\nmail = {{DOTS_EMAIL}} & {{DOTS_NAME}}\n' >"$C/.tmplrc.tmpl"
  DOTS_NAME='A & B' DOTS_EMAIL='a@b.c' run configure
  [ "$status" -eq 0 ]
  [ ! -L "$HOME/.tmplrc" ]
  [ "$(cat "$HOME/.tmplrc")" = $'name = A & B\nmail = a@b.c & A & B' ]
  reset_changes
  DOTS_NAME='A & B' DOTS_EMAIL='a@b.c' run configure
  [ "$(changes)" -eq 0 ]
}

@test "a missing template key is an error" {
  printf 'name = {{DOTS_NAME}}\n' >"$C/.tmplrc.tmpl"
  run configure
  [ "$status" -eq 1 ]
  [[ $output == *"DOTS_NAME is not set"* ]]
  [ ! -e "$HOME/.tmplrc" ]
}

@test "files listed in COPY are copied, not linked" {
  app demo 'COPY=(.config/tool/conf)'
  run configure
  [ ! -L "$HOME/.config/tool/conf" ]
  [ "$(cat "$HOME/.config/tool/conf")" = nested ]
  [ -L "$HOME/.demorc" ]
}

@test "a recorded link whose source left the repo is removed" {
  configure
  rm "$C/.demorc"
  run configure
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/.demorc" ] && [ ! -L "$HOME/.demorc" ]
  [ "$(wc -l <"$RECORDS" | tr -d ' ')" -eq 1 ]
}

@test "a stale target that is no longer ours is left alone" {
  configure
  rm "$C/.demorc" "$HOME/.demorc"
  echo mine >"$HOME/.demorc"
  run configure
  [ "$(cat "$HOME/.demorc")" = mine ]
}

@test "dry-run places nothing and records nothing" {
  DOTS_DRY_RUN=true run configure
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/.demorc" ] && [ ! -L "$HOME/.demorc" ]
  [ ! -e "$RECORDS" ]
  [[ $output == *"[dry-run] ln -s"* ]]
}

@test "unlink removes our links and restores the latest backup" {
  echo mine >"$HOME/.demorc"
  configure
  run runner demo delete
  [ "$status" -eq 0 ]
  [ "$(cat "$HOME/.demorc")" = mine ]
  [ ! -e "$HOME/.config/tool/conf" ]
  [ ! -e "$RECORDS" ]
}

@test "unlink leaves a copy edited after it was placed, with a warning" {
  app demo 'COPY=(.config/tool/conf)'
  configure
  echo edited >"$HOME/.config/tool/conf"
  run runner demo delete
  [ "$status" -eq 0 ]
  [ "$(cat "$HOME/.config/tool/conf")" = edited ]
  [[ $output == *"changed after dots placed it"* ]]
  [ ! -L "$HOME/.demorc" ]
}

@test "unlink never removes a link that points elsewhere" {
  configure
  rm "$HOME/.demorc"
  ln -s /etc/hostname "$HOME/.demorc"
  run runner demo delete
  [ "$(readlink "$HOME/.demorc")" = /etc/hostname ]
}

@test "status reports linked, missing, drift, stale and none" {
  run config_status
  [ "$output" = missing ]
  configure
  run config_status
  [ "$output" = linked ]
  rm "$HOME/.demorc"
  echo mine >"$HOME/.demorc"
  run config_status
  [ "$output" = drift ]
  rm "$HOME/.demorc"
  configure
  rm "$C/.demorc"
  run config_status
  [ "$output" = stale ]
  app other ''
  run runner other _configstatus
  [ "$output" = none ]
}

@test "status of a template without its keys falls back to the record" {
  printf 'name = {{DOTS_NAME}}\n' >"$C/.tmplrc.tmpl"
  DOTS_NAME=Ada configure
  run config_status
  [ "$output" = linked ]
  echo edited >"$HOME/.tmplrc"
  run config_status
  [ "$output" = drift ]
}
