# Battery segment for herdr's tab bar ([ui] tab_bar_right, type = "command").
# Icons match the tmux status line (modules/tmux/files/scripts/status_right.sh):
#   ⚡ charging   🔌 on AC, charged or not charging   🔋 on battery
# Exits non-zero on a machine without a battery; herdr clears a command
# entry whose command fails, so the segment disappears there.

if [[ $OSTYPE == darwin* ]]; then
  # pmset -g batt second line: " -InternalBattery-0 (id=...)\t100%; charged; 0:00 remaining ..."
  line=$(pmset -g batt | grep -m1 'InternalBattery')
  pct=${line#*$'\t'}
  pct=${pct%%;*}
  state=${line#*; }
  state=${state%%;*}
  case $state in
    charging) icon="⚡" ;;
    charged | "AC attached" | finishing*) icon="🔌" ;;
    *) icon="🔋" ;;
  esac
else
  pct=
  icon=
  for dir in /sys/class/power_supply/BAT*; do
    [[ -r $dir/capacity ]] || continue
    read -r pct <"$dir/capacity"
    pct="$pct%"
    read -r state <"$dir/status" 2>/dev/null || state=Unknown
    case $state in
      Charging) icon="⚡" ;;
      Full | "Not charging") icon="🔌" ;;
      *) icon="🔋" ;;
    esac
    break
  done
  [[ -n $pct ]] || exit 1
fi

printf '%s %s\n' "$icon" "$pct"
