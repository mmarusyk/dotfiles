#!/usr/bin/env bash
# .env parser and dots_env. The file is read as KEY=VALUE text and never
# executed: no export, no $VAR expansion, no $(...). A value comes from, in
# order: the environment, .env, a prompt (saved back to .env), else failure.
# An empty value counts as unset.

DOTS_ENV_KEY_RE='^[A-Z_][A-Z0-9_]*$'

dots_env_file() { printf '%s/.env' "$DOTS_ROOT"; }

# dots_env_each FILE FUNCTION: calls FUNCTION KEY VALUE for each entry.
# Returns 1 with the line number on the first invalid line.
dots_env_each() {
  local file=$1 fn=$2 n=0 line key val
  while IFS= read -r line || [ -n "$line" ]; do
    n=$((n + 1))
    line=${line%$'\r'}
    line=${line#"${line%%[![:space:]]*}"}
    line=${line%"${line##*[![:space:]]}"}
    case $line in '' | '#'*) continue ;; esac
    key=${line%%=*}
    if [ "$key" = "$line" ] || ! [[ $key =~ $DOTS_ENV_KEY_RE ]]; then
      log_error "$file:$n: invalid line (expected KEY=VALUE with KEY like DOTS_NAME)"
      return 1
    fi
    val=${line#*=}
    case $val in
      \"*\") val=${val#\"} && val=${val%\"} ;;
      \'*\') val=${val#\'} && val=${val%\'} ;;
    esac
    "$fn" "$key" "$val"
  done <"$file"
}

# _dots_env_set KEY VALUE: sets and exports KEY unless it already has a value.
_dots_env_set() {
  if [ -z "${!1-}" ] && [ -n "$2" ]; then
    printf -v "$1" '%s' "$2"
    export "${1?}"
  fi
}

_dots_env_ignore() { :; }

# dots_env_load [FILE]: loads .env into the environment. Returns 1 on a parse error.
dots_env_load() {
  local file=${1:-$(dots_env_file)}
  [ -f "$file" ] || return 0
  dots_env_each "$file" _dots_env_set
}

# dots_env_check [FILE]: validates without loading.
dots_env_check() {
  local file=${1:-$(dots_env_file)}
  [ -f "$file" ] || return 0
  dots_env_each "$file" _dots_env_ignore
}

# _dots_env_save KEY VALUE: writes KEY to .env (mode 600), replacing any old line.
_dots_env_save() {
  local file tmp
  file=$(dots_env_file)
  if [ ! -f "$file" ]; then
    (umask 077 && : >"$file")
  fi
  tmp=$(mktemp "$file.XXXXXX")
  grep -v "^$1=" "$file" >"$tmp" || true
  printf '%s="%s"\n' "$1" "$2" >>"$tmp"
  chmod 600 "$tmp"
  mv "$tmp" "$file"
  _dots_record_change "save $1 to .env"
}

# dots_env KEY [PROMPT]: makes sure KEY has a value, asking for it when needed.
dots_env() {
  local key=$1 prompt=${2:-$1} val
  if ! [[ $key =~ $DOTS_ENV_KEY_RE ]]; then
    log_error "invalid key name: $key"
    return 1
  fi
  if [ -n "${!key-}" ]; then return 0; fi
  if [ "${DOTS_DRY_RUN:-false}" = true ]; then
    _dots_log info "[dry-run] would ask for $key"
    printf -v "$key" '<%s>' "$key"
    export "${key?}"
    return 0
  fi
  if [ ! -t 0 ]; then
    log_error "$key is not set; set $key in .env (--yes cannot make up a value)"
    return 1
  fi
  if dots_is_secret_key "$key"; then
    read -r -s -p "$prompt: " val
    printf '\n' >&2
  else
    read -r -p "$prompt: " val
  fi
  if [ -z "$val" ]; then
    log_error "no value given for $key"
    return 1
  fi
  _dots_env_save "$key" "$val"
  printf -v "$key" '%s' "$val"
  export "${key?}"
}
