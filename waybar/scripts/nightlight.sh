#!/usr/bin/env bash
set -euo pipefail

START_HOUR=20
END_HOUR=7
NIGHT_TEMP=2500
DAY_TEMP=6500

hour=$((10#$(date +%H)))
is_night=$(( hour >= START_HOUR || hour < END_HOUR ))
temp=$(hyprctl hyprsunset temperature 2>/dev/null || echo "$DAY_TEMP")

if [[ "${1:-}" == "toggle" ]]; then
  if (( temp < 6000 )); then
    hyprctl hyprsunset temperature "$DAY_TEMP" >/dev/null
    hyprctl hyprsunset identity >/dev/null
  else
    hyprctl hyprsunset temperature "$NIGHT_TEMP" >/dev/null
  fi
  pkill -RTMIN+8 waybar || true
  exit 0
fi

if (( ! is_night )); then
  echo '{}'
elif (( temp < 6000 )); then
  printf '{"text": "󰖔 ", "class": "on", "tooltip": "shift to day"}\n' "$temp"
else
  echo '{"text": "󰖨 ", "class": "off", "tooltip": "shift to night"}'
fi
