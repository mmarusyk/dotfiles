#!/usr/bin/env bash
# Dependency requirer: app metadata, DEPENDS expansion and ordering.
# Metadata comes from running the app's data in its own process (runner
# "_info"), and is kept in DOTS_M_<field>_<app> variables because bash 3.2
# has no associative arrays.

DOTS_APP_NAME_RE='^[a-z0-9][a-z0-9_-]*$'

_dots_san() { printf '%s' "${1//-/_}"; }

dots_app_exists() {
  [[ $1 =~ $DOTS_APP_NAME_RE ]] || return 1
  [ -f "$DOTS_ROOT/apps/$1.sh" ] || [ -d "$DOTS_ROOT/apps/$1" ]
}

# dots_all_apps: every app name, sorted.
dots_all_apps() {
  local f name
  for f in "$DOTS_ROOT"/apps/*; do
    [ -e "$f" ] || continue
    name=${f##*/}
    name=${name%.sh}
    printf '%s\n' "$name"
  done | LC_ALL=C sort -u
}

# dots_meta_load APP: reads deps, protected, configure_as_dep, supported and
# contract.
dots_meta_load() {
  local app=$1 san out line loaded
  san=$(_dots_san "$app")
  loaded="DOTS_M_loaded_$san"
  if [ -n "${!loaded-}" ]; then return 0; fi
  if ! out=$(bash "$DOTS_LIB/runner.sh" "$app" _info); then
    log_error "cannot load apps/$app"
    return 1
  fi
  while IFS= read -r line; do
    case $line in *=*) printf -v "DOTS_M_${line%%=*}_$san" '%s' "${line#*=}" ;; esac
  done <<<"$out"
  printf -v "$loaded" 1
}

# dots_meta APP FIELD
dots_meta() {
  local v
  v="DOTS_M_${2}_$(_dots_san "$1")"
  printf '%s' "${!v-}"
}

_dots_in_list() { # NEEDLE ITEMS...
  local needle=$1 item
  shift
  for item in "$@"; do
    if [ "$item" = "$needle" ]; then return 0; fi
  done
  return 1
}

# _dots_note_needer DEP APP: records that APP needs DEP, once.
_dots_note_needer() {
  local v cur
  v="DOTS_NEEDED_BY_$(_dots_san "$1")"
  cur=${!v-}
  # shellcheck disable=SC2086  # app names never contain spaces or globs
  if _dots_in_list "$2" $cur; then return 0; fi
  printf -v "$v" '%s' "${cur:+$cur }$2"
}

# dots_needed_by APP: the apps that added APP as a dependency, joined by ", ".
# Empty for an app named by the owner (CLI or profile).
dots_needed_by() {
  local v n out=''
  v="DOTS_NEEDED_BY_$(_dots_san "$1")"
  # shellcheck disable=SC2086  # app names never contain spaces or globs
  for n in ${!v-}; do
    out+="${out:+, }$n"
  done
  printf '%s' "$out"
}

# dots_expand_deps: adds missing dependencies to DOTS_TARGETS, with a warning,
# and records which apps needed each added dependency (dots_needed_by).
dots_expand_deps() {
  local i=0 app dep v
  while [ "$i" -lt "${#DOTS_TARGETS[@]}" ]; do
    app=${DOTS_TARGETS[$i]}
    dots_meta_load "$app" || return 1
    for dep in $(dots_meta "$app" deps); do
      if ! dots_app_exists "$dep"; then
        log_error "$app depends on unknown app '$dep'"
        return 1
      fi
      if ! _dots_in_list "$dep" "${DOTS_TARGETS[@]}"; then
        log_warn "adding $dep (needed by $app)"
        DOTS_TARGETS+=("$dep")
        _dots_note_needer "$dep" "$app"
      else
        # Already there: a record exists only when an earlier needer added it.
        v="DOTS_NEEDED_BY_$(_dots_san "$dep")"
        if [ -n "${!v-}" ]; then _dots_note_needer "$dep" "$app"; fi
      fi
    done
    i=$((i + 1))
  done
}

# _dots_visit APP: depth-first visit for dots_sort. Only DOTS_TARGETS count.
_dots_visit() {
  local app=$1 dep state_var start k cycle
  state_var="DOTS_V_$(_dots_san "$app")"
  case ${!state_var-} in
    done) return 0 ;;
    visiting)
      start=0
      while [ "${DOTS_STACK[$start]}" != "$app" ]; do start=$((start + 1)); done
      cycle=''
      k=$start
      while [ "$k" -lt "${#DOTS_STACK[@]}" ]; do
        cycle+="${DOTS_STACK[$k]} → "
        k=$((k + 1))
      done
      log_error "dependency cycle: $cycle$app"
      return 1
      ;;
  esac
  printf -v "$state_var" '%s' visiting
  DOTS_STACK+=("$app")
  dots_meta_load "$app" || return 1
  for dep in $(dots_meta "$app" deps); do
    _dots_in_list "$dep" "${DOTS_TARGETS[@]}" || continue
    _dots_visit "$dep" || return 1
  done
  unset "DOTS_STACK[$((${#DOTS_STACK[@]} - 1))]"
  printf -v "$state_var" '%s' 'done'
  DOTS_ORDER+=("$app")
}

# dots_sort: sets DOTS_ORDER to DOTS_TARGETS with dependencies first.
# A cycle is an error that names the cycle.
dots_sort() {
  local app
  DOTS_ORDER=()
  DOTS_STACK=()
  for app in "${DOTS_TARGETS[@]}"; do
    unset "DOTS_V_$(_dots_san "$app")"
  done
  for app in "${DOTS_TARGETS[@]}"; do
    _dots_visit "$app" || return 1
  done
}

# dots_depends_on APP DEP: true if APP lists DEP in DEPENDS.
dots_depends_on() {
  local d
  for d in $(dots_meta "$1" deps); do
    if [ "$d" = "$2" ]; then return 0; fi
  done
  return 1
}
