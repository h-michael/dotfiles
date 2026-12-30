#!/usr/bin/env bash

set -euo pipefail

status="OFF"
icon="󰂰"
connections="No devices connected"

if bluetoothctl show | grep -q "Powered: yes"; then
  status="ON"
  icon="󰂯"

  connected=$(bluetoothctl devices Connected 2>/dev/null | sed -n 's/^Device [0-9A-Fa-f:]* //p' | paste -sd ', ' - || true)
  if [[ -n "$connected" ]]; then
    status="CONNECTED"
    icon="󰂱"
    connections="$connected"
  fi
fi

echo "{\"text\": \"$icon $status\", \"tooltip\": \"$connections\"}"
