#!/usr/bin/env bash
# Claude Code powerline status line

input=$(cat)
printf '%s' "$input" > /tmp/statusline-input.json 2>/dev/null

PL_R="$(printf '\xee\x82\xb0')"
PLS_R="$(printf '\xee\x82\xb1')"
PL_L="$(printf '\xee\x82\xb2')"
PLS_L="$(printf '\xee\x82\xb3')"

# Gruvbox dark palette (256-color approximations)
DIR_BG=66      # gruvbox blue   #458588
GIT_BG=100     # gruvbox green  #98971a
INFO_BG=239    # gruvbox bg2    #504945
FG_MAIN=223    # gruvbox fg1    #ebdbb2
FG_DIM=246     # gruvbox fg4    #a89984

cwd=$(echo "$input"          | jq -r '.workspace.current_dir // .cwd // ""')
model=$(echo "$input"        | jq -r '.model.display_name // .model.id // .model // ""')
effort=$(echo "$input"       | jq -r '.effort.level // .effort // .output_style.name // ""')
used_pct=$(echo "$input"     | jq -r '.context_window.used_percentage // empty')
sess_pct=$(echo "$input"     | jq -r '.rate_limits.five_hour.used_percentage // empty')
sess_reset=$(echo "$input"   | jq -r '.rate_limits.five_hour.resets_at // empty')
week_pct=$(echo "$input"     | jq -r '.rate_limits.seven_day.used_percentage // empty')
term_cols=$(echo "$input" | jq -r '.terminal.width // empty')
if [ -z "$term_cols" ]; then
  # Claude Code captures stdout so tput cols fails; read from controlling tty instead
  term_cols=$(stty size </dev/tty 2>/dev/null | awk '{print $2}')
fi
[ -z "$term_cols" ] && term_cols=${COLUMNS:-$(tput cols 2>/dev/null || echo 120)}
# Claude Code's UI reserves a few columns of chrome around the statusline
term_cols=$(( term_cols - 4 ))

short_dir="${cwd/#$HOME/\~}"

git_branch=""
if [ -n "$cwd" ] && git -C "$cwd" --no-optional-locks rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  git_branch=$(git -C "$cwd" --no-optional-locks symbolic-ref --short HEAD 2>/dev/null \
               || git -C "$cwd" --no-optional-locks rev-parse --short HEAD 2>/dev/null)
fi

# Gruvbox accent colors (gradient by usage)
GB_GREEN=142   # #b8bb26
GB_YELLOW=214  # #fabd2f
GB_ORANGE=208  # #fe8019
GB_RED=167     # #fb4934
GB_AQUA=108    # #8ec07c

# Color picker by percentage
pct_color() {
  local p=$1
  if   [ "$p" -lt 50 ]; then echo $GB_GREEN
  elif [ "$p" -lt 75 ]; then echo $GB_YELLOW
  elif [ "$p" -lt 90 ]; then echo $GB_ORANGE
  else                       echo $GB_RED
  fi
}

# Build a fancy 10-cell progress bar with colored fill and dim empty.
# Usage: make_bar <pct_int>  -> echoes ANSI string
make_bar() {
  local pct=$1 width=10 filled empty bar="" i color
  filled=$(( (pct + 5) / 10 ))
  [ "$filled" -gt "$width" ] && filled=$width
  empty=$(( width - filled ))
  color=$(pct_color "$pct")
  bar+=$(printf '\033[38;5;%dm' "$color")
  for ((i=0; i<filled; i++)); do bar+="█"; done
  bar+=$(printf '\033[38;5;%dm' "$FG_DIM")
  for ((i=0; i<empty; i++));  do bar+="░"; done
  bar+=$(printf '\033[0m')
  printf '%s' "$bar"
}

# Format seconds-from-now as "2h13m" / "47m" / "30s"
fmt_eta() {
  local secs=$1
  [ "$secs" -le 0 ] && { printf 'now'; return; }
  local h=$(( secs / 3600 )) m=$(( (secs % 3600) / 60 ))
  if [ "$h" -gt 0 ]; then printf '%dh%02dm' "$h" "$m"
  elif [ "$m" -gt 0 ]; then printf '%dm' "$m"
  else printf '%ds' "$secs"
  fi
}

ctx_bar=""
if [ -n "$used_pct" ]; then
  pct_int=${used_pct%.*}
  ctx_bar="$(make_bar "$pct_int") $(printf '\033[38;5;%dm%d%%\033[0m' "$(pct_color "$pct_int")" "$pct_int")"
fi

# Visible width = char count after stripping ANSI escapes (each glyph used is 1 column).
# Use perl for both strip and length so multi-byte UTF-8 chars count as 1, not their byte width.
visible_width() {
  printf '%s' "$1" | perl -CSD -ne 's/\e\[[0-9;]*m//g; print length($_)'
}

# --- Build LEFT side ---
left=""
prev=""
seg_left() {
  local cur_bg=$1 cur_fg=$2 text=$3
  if [ -z "$prev" ]; then
    left+="$(printf '\033[48;5;%dm\033[38;5;%dm %s ' "$cur_bg" "$cur_fg" "$text")"
  else
    left+="$(printf '\033[38;5;%dm\033[48;5;%dm%s\033[38;5;%dm %s ' "$prev" "$cur_bg" "$PL_R" "$cur_fg" "$text")"
  fi
  prev=$cur_bg
}

seg_left $DIR_BG $FG_MAIN " $short_dir"
[ -n "$git_branch" ] && seg_left $GIT_BG $FG_MAIN " $git_branch"
left+="$(printf '\033[0m\033[38;5;%dm%s\033[0m' "$prev" "$PL_R")"

# Label helper: dim label + colored bar + colored pct, optional suffix.
gauge() {
  local label=$1 pct=$2 suffix=$3 pct_int
  pct_int=${pct%.*}
  local out
  out="$(printf '\033[38;5;%dm%s\033[0m ' "$FG_DIM" "$label")"
  out+="$(make_bar "$pct_int") "
  out+="$(printf '\033[38;5;%dm%d%%\033[0m' "$(pct_color "$pct_int")" "$pct_int")"
  [ -n "$suffix" ] && out+="$(printf ' \033[38;5;%dm%s\033[0m' "$FG_DIM" "$suffix")"
  printf '%s' "$out"
}

gauges=()
[ -n "$used_pct" ] && gauges+=("$(gauge "ctx" "$used_pct" "")")

if [ -n "$sess_pct" ]; then
  eta=""
  if [ -n "$sess_reset" ]; then
    now=$(date +%s)
    eta="↻ $(fmt_eta $(( sess_reset - now )))"
  fi
  gauges+=("$(gauge "5h " "$sess_pct" "$eta")")
fi
[ -n "$week_pct" ] && gauges+=("$(gauge "7d " "$week_pct" "")")

if [ ${#gauges[@]} -gt 0 ]; then
  sep="$(printf '  \033[38;5;%dm%s\033[0m  ' "$FG_DIM" "$PLS_R")"
  joined=""
  for g in "${gauges[@]}"; do
    [ -n "$joined" ] && joined+="$sep"
    joined+="$g"
  done
  left+="$(printf '  %s' "$joined")"
fi

# --- Build RIGHT side ---
right=""
right_parts=()
[ -n "$model" ]  && [ "$model" != "null" ]  && right_parts+=("$model")
[ -n "$effort" ] && [ "$effort" != "null" ] && right_parts+=("$effort")

if [ ${#right_parts[@]} -gt 0 ]; then
  right+="$(printf '\033[38;5;%dm%s\033[48;5;%dm\033[38;5;%dm' "$INFO_BG" "$PL_L" "$INFO_BG" "$FG_MAIN")"
  first=1
  for part in "${right_parts[@]}"; do
    if [ $first -eq 1 ]; then
      right+="$(printf ' %s ' "$part")"
      first=0
    else
      right+="$(printf '\033[38;5;%dm%s\033[38;5;%dm %s ' "$FG_DIM" "$PLS_L" "$FG_MAIN" "$part")"
    fi
  done
  right+="$(printf '\033[0m')"
fi

# --- Pad and print ---
left_w=$(visible_width "$left")
right_w=$(visible_width "$right")
pad=$(( term_cols - left_w - right_w ))
[ "$pad" -lt 1 ] && pad=1
spaces=$(printf '%*s' "$pad" '')

printf '%s%s%s' "$left" "$spaces" "$right"
