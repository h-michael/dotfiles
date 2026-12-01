#!/usr/bin/env bash
# Extract text from a screenshot region with OCR and copy it

# Keep hyprpicker alive until after grim captures so the screenshot sees the
# frozen overlay rather than live content shifting during teardown.
# The freeze only exists under Hyprland; other compositors skip it.
cleanup_freeze() {
  [[ -n $PID ]] && kill $PID 2>/dev/null
}
trap cleanup_freeze EXIT

PID=""
if [[ -n $HYPRLAND_INSTANCE_SIGNATURE ]]; then
  hyprpicker -r -z >/dev/null 2>&1 &
  PID=$!
  sleep .1
fi
SELECTION=$(slurp 2>/dev/null)

[[ -z $SELECTION ]] && exit 0

TEXT=$(grim -g "$SELECTION" - | tesseract stdin stdout --oem 1 --psm 6 -l eng+jpn --dpi 300 -c preserve_interword_spaces=1 2>/dev/null) || exit 1

[[ -z $TEXT ]] && exit 1

printf "%s" "$TEXT" | wl-copy
notify-send "Text copied"
