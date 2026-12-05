#!/usr/bin/env bats
# git app: name and email come from the environment, .env, the global git
# config, then a prompt.

setup() {
  load helpers
  setup_dots
  cp "$DOTS_REPO/apps/git.sh" "$DOTS_ROOT/apps/git.sh"
  cp -R "$DOTS_REPO/configs/git" "$DOTS_ROOT/configs/git"
  unset GIT_CONFIG_GLOBAL XDG_CONFIG_HOME
  STUB="$BATS_TEST_TMPDIR/bin"
  GCONF="$BATS_TEST_TMPDIR/gconf"
  mkdir -p "$STUB" "$GCONF"
  # A git that answers `config --global KEY` from files in $GCONF, and exits 1
  # for an unset key like the real one. The test containers have no git.
  cat >"$STUB/git" <<'STUBEOF'
#!/bin/sh
if [ "$1" = config ] && [ "$2" = --global ] && [ -f "$GCONF/$3" ]; then
  cat "$GCONF/$3"
  exit 0
fi
exit 1
STUBEOF
  chmod +x "$STUB/git"
  export GCONF
  PATH="$STUB:$PATH"
}

configure() { runner git configure </dev/null; }

@test "the name and email come from the global git config without asking" {
  echo 'Ada Lovelace' >"$GCONF/user.name"
  echo 'ada@example.com' >"$GCONF/user.email"
  run configure
  [ "$status" -eq 0 ]
  grep -q '^  name = Ada Lovelace$' "$HOME/.gitconfig"
  grep -q '^  email = ada@example.com$' "$HOME/.gitconfig"
  [[ $output != *"Value for"* ]]
}

@test "no email anywhere without a terminal fails with the .env hint" {
  echo 'Ada Lovelace' >"$GCONF/user.name"
  run configure
  [ "$status" -eq 1 ]
  [[ $output == *"DOTS_EMAIL is not set; set DOTS_EMAIL in .env"* ]]
  [ ! -e "$HOME/.gitconfig" ]
}

@test "no global git config at all falls through to the same error" {
  run configure
  [ "$status" -eq 1 ]
  [[ $output == *"is not set; set DOTS_"*" in .env"* ]]
  [[ $output != *"fatal"* ]]
}

@test "the dots settings win over the global git config" {
  echo 'Ada Lovelace' >"$GCONF/user.name"
  echo 'ada@example.com' >"$GCONF/user.email"
  printf 'DOTS_NAME=Ada\n' >"$DOTS_ROOT/.env"
  run configure
  [ "$status" -eq 0 ]
  grep -q '^  name = Ada$' "$HOME/.gitconfig"
  grep -q '^  email = ada@example.com$' "$HOME/.gitconfig"
}

@test "values from the global git config are not saved to .env" {
  echo 'Ada Lovelace' >"$GCONF/user.name"
  echo 'ada@example.com' >"$GCONF/user.email"
  run configure
  [ "$status" -eq 0 ]
  [ ! -e "$DOTS_ROOT/.env" ]
}

@test "a dry run with only the global name asks for the email, not the name" {
  echo 'Ada Lovelace' >"$GCONF/user.name"
  DOTS_DRY_RUN=true run configure
  [ "$status" -eq 0 ]
  [[ $output == *"would ask for DOTS_EMAIL"* ]]
  [[ $output != *"would ask for DOTS_NAME"* ]]
}

@test "a dry run with only the global email asks for the name, not the email" {
  echo 'ada@example.com' >"$GCONF/user.email"
  DOTS_DRY_RUN=true run configure
  [ "$status" -eq 0 ]
  [[ $output == *"would ask for DOTS_NAME"* ]]
  [[ $output != *"would ask for DOTS_EMAIL"* ]]
}

# without_git: puts a bin dir on PATH with links to every command on the
# current PATH except git, so git is absent even on a host that has it.
without_git() {
  local dir="$BATS_TEST_TMPDIR/nogit" saved_ifs=$IFS d f
  mkdir -p "$dir"
  IFS=:
  # shellcheck disable=SC2086  # split PATH on ':'
  for d in $PATH; do
    IFS=$saved_ifs
    for f in "$d"/*; do
      if [ -x "$f" ] && [ ! -d "$f" ] && [ "${f##*/}" != git ]; then
        ln -s "$f" "$dir/${f##*/}" 2>/dev/null || true
      fi
    done
    IFS=:
  done
  IFS=$saved_ifs
  PATH="$dir"
}

@test "a dry run without git shows placeholders and no git error" {
  without_git
  if command -v git >/dev/null 2>&1; then
    echo "git is still on PATH" >&2
    return 1
  fi
  DOTS_DRY_RUN=true run configure
  [ "$status" -eq 0 ]
  [[ $output == *"would ask for DOTS_NAME"* ]]
  [[ $output == *"would ask for DOTS_EMAIL"* ]]
  [[ $output != *"not found"* ]]
}
