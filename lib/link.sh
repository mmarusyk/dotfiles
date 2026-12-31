#!/usr/bin/env bash
# Config linker: link, render, copy, backup, unlink.
#
# Each file under configs/A/ goes to $HOME/<path>:
#   normal file      -> symlink
#   *.tmpl           -> {{KEY}} filled from env/.env, written as a copy
#   listed in COPY   -> copy
#   listed in MERGE  -> app_merge_config owns the merge, local file survives delete
# Every other placed file is recorded in $DOTS_STATE/links/<app>.list as
# "mode<TAB>target<TAB>source<TAB>checksum" (target relative to $HOME).

_dots_links_file() { printf '%s/links/%s.list' "$DOTS_STATE" "$1"; }

_dots_records_load() {
  local file mode target src sum
  file=$(_dots_links_file "$1")
  REC_MODE=()
  REC_TGT=()
  REC_SRC=()
  REC_SUM=()
  [ -f "$file" ] || return 0
  while IFS=$'\t' read -r mode target src sum; do
    [ -n "$target" ] || continue
    REC_MODE+=("$mode")
    REC_TGT+=("$target")
    REC_SRC+=("$src")
    REC_SUM+=("$sum")
  done <"$file"
}

# _dots_record_index TARGET: sets REC_I to the record for TARGET.
_dots_record_index() {
  local j=0
  while [ "$j" -lt "${#REC_TGT[@]}" ]; do
    if [ "${REC_TGT[$j]}" = "$1" ]; then
      REC_I=$j
      return 0
    fi
    j=$((j + 1))
  done
  return 1
}

# _dots_rec_is_ours INDEX: the target is still exactly what dots placed.
_dots_rec_is_ours() {
  local abs="$HOME/${REC_TGT[$1]}"
  case ${REC_MODE[$1]} in
    link) [ -L "$abs" ] && [ "$(readlink "$abs")" = "${REC_SRC[$1]}" ] ;;
    *) [ -f "$abs" ] && [ ! -L "$abs" ] && [ "$(dots_sha256 "$abs")" = "${REC_SUM[$1]}" ] ;;
  esac
}

# _dots_cfg_mode TARGET SOURCE: prints link, copy, merge or render.
_dots_cfg_mode() {
  local c
  case $2 in *.tmpl)
    echo render
    return 0
    ;;
  esac
  for c in ${MERGE[@]+"${MERGE[@]}"}; do
    if [ "$c" = "$1" ]; then
      echo merge
      return 0
    fi
  done
  for c in ${COPY[@]+"${COPY[@]}"}; do
    if [ "$c" = "$1" ]; then
      echo copy
      return 0
    fi
  done
  echo link
}

# _dots_render SOURCE OUT [noprompt]: fills {{KEY}} with plain substitution.
# A missing key is an error; with noprompt it returns 3 instead of asking.
_dots_render() {
  local src=$1 out=$2 noprompt=${3:-} content key keys
  content=$(
    cat "$src"
    printf x
  )
  content=${content%x}
  keys=$(grep -o '{{[A-Z_][A-Z0-9_]*}}' "$src" | LC_ALL=C sort -u | tr -d '{}') || keys=''
  for key in $keys; do
    if [ -n "$noprompt" ]; then
      [ -n "${!key-}" ] || return 3
    else
      dots_env "$key" "Value for $key (used in ${src#"$DOTS_ROOT"/})" || return 1
    fi
    _dots_replace content "$content" "{{$key}}" "${!key}"
  done
  printf '%s' "$content" >"$out"
}

# _dots_target_correct MODE ABS SOURCE DESIRED
_dots_target_correct() {
  case $1 in
    link) [ -L "$2" ] && [ "$(readlink "$2")" = "$3" ] ;;
    *) [ -f "$2" ] && [ ! -L "$2" ] && cmp -s "$2" "$4" ;;
  esac
}

_dots_place() { # MODE SOURCE DESIRED ABS
  local parent
  parent=$(dirname "$4")
  if [ ! -d "$parent" ]; then run mkdir -p "$parent"; fi
  case $1 in
    link) run ln -s "$2" "$4" ;;
    *) run cp "$3" "$4" ;;
  esac
}

_dots_backup() { # ABS TARGET
  local bk="$DOTS_STATE/backups/${DOTS_RUN_ID:-manual}/$2"
  run mkdir -p "$(dirname "$bk")"
  run mv "$1" "$bk"
  if [ "${DOTS_DRY_RUN:-false}" != true ]; then log_info "moved old ~/$2 to $bk"; fi
}

_dots_plural() { # COUNT WORD SUFFIX
  if [ "$1" -eq 1 ]; then printf '%s %s %s' "$1" "$2" "$3"; else printf '%s %ss %s' "$1" "$2" "$3"; fi
}

# _dots_counts_detail: turns the per-mode counters into a report detail.
_dots_counts_detail() {
  local parts=''
  if [ "$n_link" -gt 0 ]; then parts+=" · $(_dots_plural "$n_link" config linked)"; fi
  if [ "$n_render" -gt 0 ]; then parts+=" · $(_dots_plural "$n_render" config rendered)"; fi
  if [ "$n_copy" -gt 0 ]; then parts+=" · $(_dots_plural "$n_copy" config copied)"; fi
  if [ "$n_stale" -gt 0 ]; then parts+=" · $(_dots_plural "$n_stale" "stale config" removed)"; fi
  if [ "$n_skip" -gt 0 ]; then parts+=" · $(_dots_plural "$n_skip" config "kept (declined)")"; fi
  if [ -n "$parts" ]; then dots_detail "${parts# · }"; fi
}

# Apps with a configurable home directory can override the merge destination.
app_merge_target() { printf '%s/%s' "$HOME" "$1"; }

# dots_link_app APP: places every config file of APP. A second run changes nothing.
dots_link_app() {
  local app=$1 i=0 j target src abs mode desired sum tmpd current=$'\n' recfile
  local n_link=0 n_copy=0 n_render=0 n_skip=0 n_stale=0
  dots_config_files "$app"
  _dots_records_load "$app"
  tmpd=$(mktemp -d "${TMPDIR:-/tmp}/dots-link.XXXXXX")
  : >"$tmpd/records"

  while [ "$i" -lt "${#DOTS_CFG_TARGETS[@]}" ]; do
    target=${DOTS_CFG_TARGETS[$i]}
    src=${DOTS_CFG_SOURCES[$i]}
    abs="$HOME/$target"
    current+="$target"$'\n'
    mode=$(_dots_cfg_mode "$target" "$src")
    if [ "$mode" = merge ]; then
      if ! app_merge_config "$src" "$(app_merge_target "$target")" apply; then
        rm -rf "$tmpd"
        return 1
      fi
      i=$((i + 1))
      continue
    fi
    desired=$src
    if [ "$mode" = render ]; then
      desired="$tmpd/render.$i"
      if ! _dots_render "$src" "$desired"; then
        rm -rf "$tmpd"
        return 1
      fi
    fi
    sum=-
    if [ "$mode" != link ]; then sum=$(dots_sha256 "$desired"); fi
    i=$((i + 1))

    if _dots_target_correct "$mode" "$abs" "$src" "$desired"; then
      log_debug "ok ~/$target"
    else
      if [ ! -e "$abs" ] && [ ! -L "$abs" ]; then
        :
      elif _dots_record_index "$target" && _dots_rec_is_ours "$REC_I"; then
        run rm -f "$abs"
      elif [ "$mode" = link ] && [ -f "$abs" ] && [ ! -L "$abs" ] && cmp -s "$abs" "$src"; then
        _dots_backup "$abs" "$target"
      elif confirm "Replace ~/$target with the dots version? The old one is moved to backups."; then
        _dots_backup "$abs" "$target"
      else
        log_warn "kept your ~/$target; it is not managed by dots"
        n_skip=$((n_skip + 1))
        continue
      fi
      _dots_place "$mode" "$src" "$desired" "$abs"
      case $mode in
        link) n_link=$((n_link + 1)) ;;
        copy) n_copy=$((n_copy + 1)) ;;
        render) n_render=$((n_render + 1)) ;;
      esac
    fi
    printf '%s\t%s\t%s\t%s\n' "$mode" "$target" "$src" "$sum" >>"$tmpd/records"
  done

  # Recorded files whose source has gone from the repo.
  j=0
  while [ "$j" -lt "${#REC_TGT[@]}" ]; do
    target=${REC_TGT[$j]}
    case $current in
      *$'\n'"$target"$'\n'*) ;;
      *)
        if _dots_rec_is_ours "$j"; then
          run rm -f "$HOME/$target"
          n_stale=$((n_stale + 1))
        elif [ -e "$HOME/$target" ]; then
          log_warn "$HOME/$target was placed by dots but has changed since; left in place"
        fi
        ;;
    esac
    j=$((j + 1))
  done

  if [ "${DOTS_DRY_RUN:-false}" != true ]; then
    recfile=$(_dots_links_file "$app")
    if [ -s "$tmpd/records" ]; then
      mkdir -p "$(dirname "$recfile")"
      mv "$tmpd/records" "$recfile"
    else
      rm -f "$recfile"
    fi
  fi
  rm -rf "$tmpd"
  _dots_counts_detail
}

# Engine default for configure: link the files under configs/A/.
dots_default_configure() { dots_link_app "$DOTS_APP"; }

# _dots_latest_backup TARGET: prints the newest backup of TARGET.
_dots_latest_backup() {
  local dir="$DOTS_STATE/backups" id
  [ -d "$dir" ] || return 1
  for id in $(ls -1 "$dir" | LC_ALL=C sort -r); do
    if [ -e "$dir/$id/$1" ] || [ -L "$dir/$id/$1" ]; then
      printf '%s' "$dir/$id/$1"
      return 0
    fi
  done
  return 1
}

# dots_unlink_app APP: removes only what dots placed and still matches the
# record, then offers to restore the latest backup.
dots_unlink_app() {
  local app=$1 j=0 target abs bk removed=0 gone
  _dots_records_load "$app"
  while [ "$j" -lt "${#REC_TGT[@]}" ]; do
    target=${REC_TGT[$j]}
    abs="$HOME/$target"
    gone=false
    if _dots_rec_is_ours "$j"; then
      run rm -f "$abs"
      removed=$((removed + 1))
      gone=true
    elif [ -e "$abs" ] || [ -L "$abs" ]; then
      log_warn "$HOME/$target changed after dots placed it; left in place"
    else
      gone=true
    fi
    if [ "$gone" = true ] && bk=$(_dots_latest_backup "$target"); then
      if confirm "Restore your old ~/$target from $bk?"; then
        run mv "$bk" "$abs"
        dots_detail "restored ~/$target"
      fi
    fi
    j=$((j + 1))
  done
  if [ "${DOTS_DRY_RUN:-false}" != true ]; then
    rm -f "$(_dots_links_file "$app")"
  fi
  if [ "$removed" -gt 0 ]; then dots_detail "$(_dots_plural "$removed" config removed)"; fi
  return 0
}

# dots_config_status APP: prints linked, drift, missing, stale or none.
# Per-file states are logged at verbose level.
dots_config_status() {
  local app=$1 i=0 j=0 target src abs mode state tmpd current=$'\n' rc
  local has_drift=false has_missing=false has_stale=false any=false
  dots_config_files "$app"
  _dots_records_load "$app"
  tmpd=$(mktemp -d "${TMPDIR:-/tmp}/dots-status.XXXXXX")
  while [ "$i" -lt "${#DOTS_CFG_TARGETS[@]}" ]; do
    target=${DOTS_CFG_TARGETS[$i]}
    src=${DOTS_CFG_SOURCES[$i]}
    abs="$HOME/$target"
    current+="$target"$'\n'
    any=true
    mode=$(_dots_cfg_mode "$target" "$src")
    i=$((i + 1))
    if [ "$mode" = merge ]; then abs=$(app_merge_target "$target"); fi
    if [ ! -e "$abs" ] && [ ! -L "$abs" ]; then
      state=missing
    elif [ "$mode" = merge ]; then
      if app_merge_config "$src" "$abs" check; then state=linked; else state=drift; fi
    elif [ "$mode" = render ]; then
      rc=0
      _dots_render "$src" "$tmpd/r" noprompt || rc=$?
      if [ "$rc" -eq 0 ]; then
        if _dots_target_correct render "$abs" "$src" "$tmpd/r"; then state=linked; else state=drift; fi
      elif _dots_record_index "$target" && _dots_rec_is_ours "$REC_I"; then
        state=linked
      else
        state=drift
      fi
    elif _dots_target_correct "$mode" "$abs" "$src" "$src"; then
      state=linked
    else
      state=drift
    fi
    case $state in
      drift) has_drift=true ;;
      missing) has_missing=true ;;
    esac
    log_debug "$state ~/$target"
  done
  while [ "$j" -lt "${#REC_TGT[@]}" ]; do
    target=${REC_TGT[$j]}
    case $current in
      *$'\n'"$target"$'\n'*) ;;
      *)
        if _dots_rec_is_ours "$j"; then
          has_stale=true
          any=true
          log_debug "stale ~/$target"
        fi
        ;;
    esac
    j=$((j + 1))
  done
  rm -rf "$tmpd"
  if [ "$any" = false ]; then
    echo none
  elif [ "$has_drift" = true ]; then
    echo drift
  elif [ "$has_missing" = true ]; then
    echo missing
  elif [ "$has_stale" = true ]; then
    echo stale
  else
    echo linked
  fi
}
