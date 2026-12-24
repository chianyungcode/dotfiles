#!/bin/sh

STATUS="$(pmset -g batt)"
PERCENTAGE="$(printf '%s\n' "${STATUS}" | grep -Eo '[0-9]+%' | head -n 1 | cut -d% -f1)"

[ -n "${PERCENTAGE}" ] || exit 0

case "${PERCENTAGE}" in
  9[0-9]|100) ICON="󰁹" ;;
  [6-8][0-9]) ICON="󱊣" ;;
  [3-5][0-9]) ICON="󱊢" ;;
  [1-2][0-9]) ICON="󱊡" ;;
  *) ICON="󰂎" ;;
esac

case "${STATUS}" in
  *"AC Power"*) ICON="󰂄" ;;
esac

sketchybar --set "${NAME}" icon="${ICON}" label="${PERCENTAGE}%"
