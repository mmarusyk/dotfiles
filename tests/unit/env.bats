#!/usr/bin/env bats
# .env parser, dots_env and secret masking.

setup() {
  load helpers
  setup_dots
  ENV_FILE="$DOTS_ROOT/.env"
}

@test "reads KEY=VALUE, skips comments and blank lines, strips quotes" {
  cat >"$ENV_FILE" <<'EOF'
# a comment

DOTS_NAME="Ada Lovelace"
DOTS_EMAIL='ada@example.com'
  PLAIN=value with spaces
EOF
  run dots_sh 'dots_env_load; printf "%s|%s|%s\n" "$DOTS_NAME" "$DOTS_EMAIL" "$PLAIN"'
  [ "$status" -eq 0 ]
  [ "$output" = "Ada Lovelace|ada@example.com|value with spaces" ]
}

@test "values are text: no \$VAR expansion and no command substitution" {
  cat >"$ENV_FILE" <<EOF
A=\$HOME
B=\$(touch $BATS_TEST_TMPDIR/pwned)
EOF
  run dots_sh 'dots_env_load; printf "%s|%s\n" "$A" "$B"'
  [ "$status" -eq 0 ]
  [ "$output" = "\$HOME|\$(touch $BATS_TEST_TMPDIR/pwned)" ]
  [ ! -e "$BATS_TEST_TMPDIR/pwned" ]
}

@test "an invalid line is an error that gives its line number" {
  printf 'GOOD=1\n\nexport BAD=2\n' >"$ENV_FILE"
  run dots_sh 'dots_env_load'
  [ "$status" -eq 1 ]
  [[ $output == *".env:3: invalid line"* ]]
}

@test "keys must be upper case" {
  printf 'lower=1\n' >"$ENV_FILE"
  run dots_sh 'dots_env_check'
  [ "$status" -eq 1 ]
  [[ $output == *".env:1:"* ]]
}

@test "the environment wins over .env" {
  printf 'DOTS_NAME=from-file\n' >"$ENV_FILE"
  DOTS_NAME=from-env run dots_sh 'dots_env_load; echo "$DOTS_NAME"'
  [ "$output" = from-env ]
}

@test "an empty value counts as unset" {
  printf 'DOTS_NAME=from-file\n' >"$ENV_FILE"
  DOTS_NAME='' run dots_sh 'dots_env_load; echo "$DOTS_NAME"'
  [ "$output" = from-file ]
}

@test "dots_env with no value and no terminal fails with a hint" {
  run dots_sh 'dots_env DOTS_NAME "Your name" </dev/null'
  [ "$status" -eq 1 ]
  [[ $output == *"set DOTS_NAME in .env"* ]]
}

@test "dots_env keeps an existing value without asking" {
  printf 'DOTS_NAME=Ada\n' >"$ENV_FILE"
  run dots_sh 'dots_env_load; dots_env DOTS_NAME </dev/null; echo "$DOTS_NAME"'
  [ "$status" -eq 0 ]
  [ "$output" = Ada ]
}

@test "dots_env in dry-run uses a placeholder and writes nothing" {
  DOTS_DRY_RUN=true run dots_sh 'dots_env DOTS_NAME </dev/null; echo "$DOTS_NAME"'
  [ "$status" -eq 0 ]
  [[ $output == *"<DOTS_NAME>"* ]]
  [ ! -e "$ENV_FILE" ]
}

@test "a saved answer creates .env with mode 600 and replaces the old line" {
  run dots_sh '_dots_env_save DOTS_NAME Ada; _dots_env_save DOTS_EMAIL a@b.c; _dots_env_save DOTS_NAME Grace'
  [ "$status" -eq 0 ]
  [ "$(ls -l "$ENV_FILE" | cut -c1-10)" = "-rw-------" ]
  [ "$(grep -c '^DOTS_NAME=' "$ENV_FILE")" -eq 1 ]
  run dots_sh 'dots_env_load; echo "$DOTS_NAME $DOTS_EMAIL"'
  [ "$output" = "Grace a@b.c" ]
}

@test "secret values are masked in logs and in run output" {
  export API_TOKEN=s3cr3t-value
  run dots_sh 'log_info "token is s3cr3t-value"; DOTS_DRY_RUN=true run curl -H "auth: s3cr3t-value" x'
  [ "$status" -eq 0 ]
  [[ $output != *s3cr3t-value* ]]
  [[ $output == *"token is ***"* ]]
  [[ $output == *"auth: ***"* ]]
}

@test "literal replace keeps & backslashes and quotes (bash 3.2 safe)" {
  run dots_sh '_dots_replace out "a {{K}} b {{K}}" "{{K}}" "x&\\1\"q"; printf "%s" "$out"'
  [ "$output" = 'a x&\1"q b x&\1"q' ]
}
