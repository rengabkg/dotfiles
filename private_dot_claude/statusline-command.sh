#!/usr/bin/env bash
# Claude Code status line: model, effort, context used, and plan usage left.
# Claude Code sends session details as JSON on stdin. Usage limits are missing
# until the first reply in a session, and each part is skipped when absent.

# One value per line, so that missing values stay as empty lines.
{
  read -r model
  read -r effort
  read -r ctx_used
  read -r five_used
  read -r five_reset
  read -r week_used
  read -r week_reset
} < <(jq -r '
  def pct: if . == null then "" else round end;
  (.model.display_name // ""),
  (.effort.level // ""),
  (.context_window.used_percentage | pct),
  (.rate_limits.five_hour.used_percentage | pct),
  (.rate_limits.five_hour.resets_at // "" | if . == "" then . else floor end),
  (.rate_limits.seven_day.used_percentage | pct),
  (.rate_limits.seven_day.resets_at // "" | if . == "" then . else floor end)
')

# Gruvbox dark colors.
dim=$'\033[38;5;246m'
text=$'\033[38;5;223m'
reset=$'\033[0m'

# Green, yellow, orange, then red as the percentage used goes up.
color() {
  if   [ "$1" -lt 50 ]; then printf '\033[38;5;142m'
  elif [ "$1" -lt 75 ]; then printf '\033[38;5;214m'
  elif [ "$1" -lt 90 ]; then printf '\033[38;5;208m'
  else                       printf '\033[38;5;167m'
  fi
}

# Time until a Unix timestamp, such as 3d4h, 2h13m, or 47m.
time_until() {
  local secs=$(( $1 - $(date +%s) ))
  [ "$secs" -lt 0 ] && secs=0
  local d=$(( secs / 86400 )) h=$(( secs % 86400 / 3600 )) m=$(( secs % 3600 / 60 ))
  if   [ "$d" -gt 0 ]; then printf '%dd%dh' "$d" "$h"
  elif [ "$h" -gt 0 ]; then printf '%dh%02dm' "$h" "$m"
  else                      printf '%dm' "$m"
  fi
}

# Usage: limit <label> <percent used> <reset timestamp>
limit() {
  local left=$(( 100 - $2 ))
  [ "$left" -lt 0 ] && left=0
  printf '%s%s %s%d%% left%s' "$dim" "$1" "$(color "$2")" "$left" "$reset"
  [ -n "$3" ] && printf ' %s(resets %s)%s' "$dim" "$(time_until "$3")" "$reset"
}

session=()
[ -n "$model" ]    && session+=("$text$model$reset")
[ -n "$effort" ]   && session+=("$text$effort$reset")
[ -n "$ctx_used" ] && session+=("${dim}context $(color "$ctx_used")$ctx_used% used$reset")

limits=()
[ -n "$five_used" ] && limits+=("$(limit 5h "$five_used" "$five_reset")")
[ -n "$week_used" ] && limits+=("$(limit 7d "$week_used" "$week_reset")")

# Join arguments with a separator.
join() {
  local line="" part
  for part in "$@"; do
    [ -n "$line" ] && line+=" $dim|$reset "
    line+="$part"
  done
  printf '%s' "$line"
}

# Number of columns a line takes up, without its color codes.
width() {
  local plain
  plain=$(printf '%s' "$1" | sed $'s/\033\\[[0-9;]*m//g')
  printf '%d' "${#plain}"
}

# Claude Code cuts off lines wider than COLUMNS - 4, so put the limits on a
# second line when everything does not fit on one.
line=$(join "${session[@]}" "${limits[@]}")
if [ "${#limits[@]}" -gt 0 ] && [ "$(width "$line")" -gt $(( ${COLUMNS:-120} - 4 )) ]; then
  join "${session[@]}"
  printf '\n'
  line=$(join "${limits[@]}")
fi
printf '%s\n' "$line"
