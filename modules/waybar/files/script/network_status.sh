#!/usr/bin/env bash

set -euo pipefail

# Read the cached Wi-Fi list (no rescan) and fetch SSID and signal in one
# nmcli call. Terse output is IN-USE:SSID:SIGNAL with ':' in SSID escaped.
active=$(nmcli -t -f IN-USE,SSID,SIGNAL dev wifi --rescan no 2>/dev/null | awk -F: '$1 == "*" { print; exit }' || true)
ssid=""
strength=0
if [[ -n "$active" ]]; then
  rest=${active#*:}
  strength=${rest##*:}
  ssid=${rest%:*}
  ssid=${ssid//\\:/:}
fi

icon="󰤯"  # disconnected by default

if [[ -n "$ssid" ]]; then
  if (( strength >= 80 )); then
    icon="󰤨"
  elif (( strength >= 60 )); then
    icon="󰤥"
  elif (( strength >= 40 )); then
    icon="󰤢"
  elif (( strength >= 20 )); then
    icon="󰤟"
  else
    icon="󰤯"
  fi
  text="$icon"
  tooltip="$ssid ($strength%)"
else
  text="$icon"
  tooltip="Disconnected"
fi

echo "{\"text\": \"$text\", \"tooltip\": \"$tooltip\"}"
