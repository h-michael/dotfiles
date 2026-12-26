#!/usr/bin/env bash
# Exit Hyprland with confirmation dialog

# Show confirmation dialog using rofi
choice=$(echo -e "Yes\nNo" | rofi -dmenu -p "Exit Hyprland?" -theme-str 'window {width: 300px;}')

if [ "$choice" = "Yes" ]; then
    hyprctl dispatch 'hl.dsp.exit()'
fi
