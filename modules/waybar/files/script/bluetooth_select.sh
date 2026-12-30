#!/usr/bin/env bash

set -euo pipefail

# Same launcher choice as power_menu.sh: fuzzel on niri, rofi on Hyprland
menu() {
    if [ -n "${NIRI_SOCKET:-}" ]; then
        fuzzel --dmenu --prompt "$1> "
    else
        rofi -dmenu -p "$1" -i -no-custom
    fi
}

# "Device <MAC> <name...>"; names may contain spaces, so keep the MAC
# in the menu entry to tell same-named devices apart.
devices=$(bluetoothctl devices | awk '/^Device / { mac = $2; name = $0; sub(/^Device [^ ]+ /, "", name); print mac " " name }')
selection=$(printf '%s\n' "$devices" | menu "Connect to") || exit 0

[[ -z "$selection" ]] && exit

mac=${selection%% *}
bluetoothctl connect "$mac"
