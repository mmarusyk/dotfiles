#!/usr/bin/env bash
# Claude Code status line. Claude Code pipes the session JSON to stdin and
# shows what this prints, one row per line.
#
# Layout and colors come from ~/.claude/statusline.conf (sourced, optional).
# Each name in STATUSLINE_LINES is a segment: seg_NAME sets SEG to its text,
# or leaves it empty to hide itself, and may set SEG_COLOR. The config file
# can define its own seg_NAME functions or override the ones below.
#
# Today's spend adds up cost.total_cost_usd across sessions, one small record
# per session under $XDG_STATE_HOME/claude-statusline.

# shellcheck disable=SC2034  # COLOR_* are read through ${!color_var}
export LC_ALL=C

# ── Defaults (statusline.conf overrides) ─────────────────────────────────────
STATUSLINE_LINES=("model effort thinking fast style agent context ctx_size cost today elapsed user_host folder branch")
STATUSLINE_SEP='  '
STATUSLINE_BAR_WIDTH=10
# ANSI SGR codes per segment ("" = no color), read as COLOR_$name.
COLOR_model=36 COLOR_effort=36 COLOR_thinking=35 COLOR_fast=33 COLOR_style=34
COLOR_agent=35 COLOR_context=33 COLOR_ctx_size=2 COLOR_cost=32 COLOR_today=32
COLOR_elapsed=2 COLOR_user_host=35 COLOR_folder=34 COLOR_branch=37
# Context bar color by usage (the context segment overrides COLOR_context).
COLOR_context_ok=32 COLOR_context_warn=33 COLOR_context_high=31
CONTEXT_WARN=50 CONTEXT_HIGH=80

# ── Session data ─────────────────────────────────────────────────────────────
model='' effort='' thinking=false fast=false style='' agent='' ctx_pct=''
ctx_size='' cost='' duration_ms='' session_id='' cwd=''
input=$(cat)
eval "$(printf '%s' "$input" | jq -r '
  @sh "model=\(.model.display_name // .model.id // "")",
  @sh "effort=\(.effort.level // "")",
  @sh "thinking=\(.thinking.enabled // false)",
  @sh "fast=\(.fast_mode // false)",
  @sh "style=\(.output_style.name // "")",
  @sh "agent=\(.agent.name // "")",
  @sh "ctx_pct=\(.context_window.used_percentage // "")",
  @sh "ctx_size=\(.context_window.context_window_size // "")",
  @sh "cost=\(.cost.total_cost_usd // "")",
  @sh "duration_ms=\(.cost.total_duration_ms // "")",
  @sh "session_id=\(.session_id // "")",
  @sh "cwd=\(.workspace.current_dir // .cwd // "")"
' 2>/dev/null)"
[ -n "$cwd" ] || cwd=$PWD

# ── Segments ─────────────────────────────────────────────────────────────────
seg_model() { SEG=${model:-unknown}; }

seg_effort() { if [ -n "$effort" ]; then SEG="effort:$effort"; fi; }

seg_thinking() { if [ "$thinking" = true ]; then SEG=thinking; fi; }

seg_fast() { if [ "$fast" = true ]; then SEG=fast; fi; }

seg_style() {
  if [ -n "$style" ] && [ "$style" != default ]; then SEG="style:$style"; fi
}

seg_agent() { if [ -n "$agent" ]; then SEG="agent:$agent"; fi; }

# Bar plus percentage, colored by how full the window is.
seg_context() {
  local pct filled i bar=''
  if [ -z "$ctx_pct" ]; then
    SEG="$(_sl_repeat '░' "$STATUSLINE_BAR_WIDTH") --%"
    return 0
  fi
  printf -v pct '%.0f' "$ctx_pct"
  filled=$(((pct * STATUSLINE_BAR_WIDTH + 50) / 100))
  [ "$filled" -le "$STATUSLINE_BAR_WIDTH" ] || filled=$STATUSLINE_BAR_WIDTH
  i=0
  while [ "$i" -lt "$STATUSLINE_BAR_WIDTH" ]; do
    if [ "$i" -lt "$filled" ]; then bar="$bar█"; else bar="$bar░"; fi
    i=$((i + 1))
  done
  SEG="$bar $pct%"
  if [ "$pct" -ge "$CONTEXT_HIGH" ]; then
    SEG_COLOR=$COLOR_context_high
  elif [ "$pct" -ge "$CONTEXT_WARN" ]; then
    SEG_COLOR=$COLOR_context_warn
  else
    SEG_COLOR=$COLOR_context_ok
  fi
}

# Window size: 200k, 1M.
seg_ctx_size() {
  local n=${ctx_size%.*}
  case $n in '' | *[!0-9]*) return 0 ;; esac
  if [ "$n" -ge 1000000 ] && [ $((n % 1000000)) -eq 0 ]; then
    SEG="$((n / 1000000))M ctx"
  else
    SEG="$((n / 1000))k ctx"
  fi
}

seg_cost() { if [ -n "$cost" ]; then printf -v SEG '$%.2f' "$cost"; fi; }

seg_today() {
  local total
  total=$(_sl_today_cost) || return 0
  if [ -n "$total" ]; then SEG="\$$total today"; fi
}

seg_elapsed() {
  local s=${duration_ms%.*}
  case $s in '' | *[!0-9]*) return 0 ;; esac
  s=$((s / 1000))
  if [ "$s" -ge 3600 ]; then
    printf -v SEG '%d:%02d:%02d' $((s / 3600)) $((s % 3600 / 60)) $((s % 60))
  else
    printf -v SEG '%02d:%02d' $((s / 60)) $((s % 60))
  fi
}

seg_user_host() { SEG="${USER:-$(id -un)}@${HOSTNAME%%.*}"; }

seg_folder() { SEG=${cwd##*/}; }

seg_branch() {
  SEG=$(git -C "$cwd" --no-optional-locks branch --show-current 2>/dev/null) || SEG=''
}

# ── Helpers ──────────────────────────────────────────────────────────────────
_sl_repeat() {
  local out='' i=0
  while [ "$i" -lt "$2" ]; do
    out="$out$1"
    i=$((i + 1))
  done
  printf '%s' "$out"
}

# Records this session's cost and prints today's total over all sessions.
# Record: "DAY CARRIED BASELINE LAST"; today's share is CARRIED + LAST - BASELINE.
# A session that runs past midnight starts the new day from its last cost, and
# a cost that drops (reset) carries what was counted so far.
_sl_today_cost() {
  local dir day rec new
  dir=${XDG_STATE_HOME:-$HOME/.local/state}/claude-statusline
  day=$(date +%F)
  mkdir -p "$dir" 2>/dev/null || return 1
  if [ -n "$session_id" ] && [ -n "$cost" ]; then
    rec=''
    if [ -f "$dir/$session_id" ]; then
      rec=$(cat "$dir/$session_id")
    else
      find "$dir" -type f -mtime +7 -delete 2>/dev/null
    fi
    new=$(awk -v rec="$rec" -v day="$day" -v cost="$cost" 'BEGIN {
      n = split(rec, a, " "); d = a[1]; c = a[2] + 0; b = a[3] + 0; l = a[4] + 0
      if (n < 4) { d = day; c = 0; b = 0; l = 0 }
      else if (d != day) { d = day; c = 0; b = l }
      if (cost + 0 < l) { c += l - b; b = 0 }
      printf "%s %.6f %.6f %.6f\n", d, c, b, cost
    }')
    printf '%s\n' "$new" >"$dir/.$session_id.$$" && mv -f "$dir/.$session_id.$$" "$dir/$session_id"
  fi
  awk -v day="$day" '$1 == day { t += $2 + $4 - $3 } END { printf "%.2f", t + 0 }' "$dir"/* 2>/dev/null
}

# ── Config ───────────────────────────────────────────────────────────────────
conf=${CLAUDE_STATUSLINE_CONF:-$HOME/.claude/statusline.conf}
# shellcheck source=/dev/null
if [ -f "$conf" ]; then . "$conf"; fi

# ── Render ───────────────────────────────────────────────────────────────────
ESC=$(printf '\033')
for line in ${STATUSLINE_LINES[@]+"${STATUSLINE_LINES[@]}"}; do
  row=''
  for name in $line; do
    declare -F "seg_$name" >/dev/null || continue
    SEG='' SEG_COLOR=''
    "seg_$name"
    [ -n "$SEG" ] || continue
    color_var="COLOR_$name"
    color=${SEG_COLOR:-${!color_var:-}}
    if [ -n "$color" ] && [ -z "${NO_COLOR:-}" ]; then SEG="${ESC}[${color}m$SEG${ESC}[0m"; fi
    if [ -n "$row" ]; then row="$row$STATUSLINE_SEP$SEG"; else row=$SEG; fi
  done
  if [ -n "$row" ]; then printf '%s\n' "$row"; fi
done
