#!/usr/bin/env bash
# dots status: read-only. One row per app: installed state and version,
# config state, and overall OK. Returns 1 if anything is not installed or
# has drifted. With --verbose, each config file's state is listed too.

dots_cmd_status() {
  local app ver inst cfg ok bad=0 i=0 w1=3 w3=7
  local apps=() insts=() vers=() cfgs=() oks=()
  for app in "${DOTS_ORDER[@]}"; do
    if [ "$(dots_meta "$app" supported)" != yes ]; then
      inst=unsupported ver=- cfg=- ok=-
    else
      inst=no
      ver=''
      if ver=$(dots_status_of "$app" 2>/dev/null); then inst=yes; fi
      cfg=$(dots_spawn "$app" _configstatus) || cfg=unknown
      cfg=${cfg##*$'\n'}
      ok=yes
      if [ "$inst" = no ]; then ok=no; fi
      case $cfg in linked | none) ;; *) ok=no ;; esac
      if [ "$ok" = no ]; then bad=1; fi
    fi
    apps+=("$app") insts+=("$inst") vers+=("${ver:--}") cfgs+=("$cfg") oks+=("$ok")
    if [ "${#app}" -gt "$w1" ]; then w1=${#app}; fi
    if [ "${#ver}" -gt "$w3" ]; then w3=${#ver}; fi
  done
  w1=$((w1 + 2))
  w3=$((w3 + 2))
  printf "%-${w1}s%-13s%-${w3}s%-9s%s\n" APP INSTALLED VERSION CONFIG OK
  while [ "$i" -lt "${#apps[@]}" ]; do
    printf "%-${w1}s%-13s%-${w3}s%-9s%s\n" "${apps[$i]}" "${insts[$i]}" "${vers[$i]}" "${cfgs[$i]}" "${oks[$i]}"
    i=$((i + 1))
  done
  return "$bad"
}
