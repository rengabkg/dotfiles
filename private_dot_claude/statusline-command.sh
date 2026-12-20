#!/usr/bin/env bash
# Claude Code status line: machine, directory, model, effort, context used, and
# plan usage left.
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
  IFS= read -r dir
} < <(jq -r '
  def pct: if . == null then "" else round end;
  (.model.display_name // ""),
  (.effort.level // ""),
  (.context_window.used_percentage | pct),
  (.rate_limits.five_hour.used_percentage | pct),
  (.rate_limits.five_hour.resets_at // "" | if . == "" then . else floor end),
  (.rate_limits.seven_day.used_percentage | pct),
  (.rate_limits.seven_day.resets_at // "" | if . == "" then . else floor end),
  (.workspace.current_dir // .cwd // "")
')

# Claude Code cuts off wider lines.
max_width=$(( ${COLUMNS:-120} - 4 ))

# Gruvbox dark colors.
dim=$'\033[38;5;246m'
text=$'\033[38;5;223m'
aqua=$'\033[38;5;108m'
blue=$'\033[38;5;109m'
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

machine=$(scutil --get ComputerName 2>/dev/null || hostname -s)
case "$dir" in
  "$HOME" | "$HOME"/*) dir="~${dir#"$HOME"}" ;;
esac
# Keep the end of a directory that is too long for one line.
room=$(( max_width - ${#machine} - 1 ))
if [ "${#dir}" -gt "$room" ] && [ "$room" -gt 1 ]; then
  dir="…${dir: -$(( room - 1 ))}"
fi
place="$aqua$machine$reset"
[ -n "$dir" ] && place+=" $blue$dir$reset"

session=()
[ -n "$model" ]    && session+=("$text$model$reset")
[ -n "$effort" ]   && session+=("$text$effort$reset")
[ -n "$ctx_used" ] && session+=("${dim}context $(color "$ctx_used")$ctx_used% used$reset")

limits=()
[ -n "$five_used" ] && limits+=("$(limit 5h "$five_used" "$five_reset")")
[ -n "$week_used" ] && limits+=("$(limit 7d "$week_used" "$week_reset")")

# Put as many groups on each line as fit, without splitting a group.
line="$place"
for group in "$(join "${session[@]}")" "$(join "${limits[@]}")"; do
  [ -z "$group" ] && continue
  longer=$(join "$line" "$group")
  if [ "$(width "$longer")" -le "$max_width" ]; then
    line="$longer"
  else
    printf '%s\n' "$line"
    line="$group"
  fi
done
printf '%s\n' "$line"
