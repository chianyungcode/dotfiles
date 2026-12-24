#!/bin/sh

# Resynchronize on each tick and after wake, even when launched mid-minute.
stamp=$(LC_ALL=C date '+%a, %d/%m %H:%M:%S')
seconds=${stamp##*:}
sketchybar --set "$NAME" label="${stamp%:*}" update_freq="$((60 - ${seconds#0}))"

