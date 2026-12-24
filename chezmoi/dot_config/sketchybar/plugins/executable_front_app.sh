#!/bin/sh

if [ "$SENDER" = "front_app_switched" ]; then
  APP="$INFO"
else
  APP="$(lsappinfo info -only name "$(lsappinfo front)" | sed -n '1s/^"\(.*\)" ASN:.*/\1/p')"
fi

if [ -n "$APP" ]; then
  sketchybar --set "$NAME" \
    label="$APP" \
    icon.background.image="app.$APP" \
    icon.background.image.drawing=on
fi
