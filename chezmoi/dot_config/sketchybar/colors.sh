# These values are consumed by sketchybarrc and plugins/wallpaper.sh.
# shellcheck disable=SC2034
glass_palette() {
  if [[ $1 == light ]]; then
    GLASS_PILL=0x89f8fbff
    GLASS_PILL_ACTIVE=0x35162538
    GLASS_BORDER=0xb0ffffff
    GLASS_BORDER_ACTIVE=0x50162538
    TEXT_COLOR=0xff101827
    TEXT_MUTED=0xe02b3546
    STATUS_ICON=0xff192536
    SHADOW_COLOR=0x38ffffff
  else
    GLASS_PILL=0x70161a24
    GLASS_PILL_ACTIVE=0x29ffffff
    GLASS_BORDER=0x56ffffff
    GLASS_BORDER_ACTIVE=0x85ffffff
    TEXT_COLOR=0xffffffff
    TEXT_MUTED=0xd0ffffff
    STATUS_ICON=0xf5ebf4ff
    SHADOW_COLOR=0x55000000
    # Keep white text legible over bright patches or an unknown background.
    if [[ $1 == mixed || $1 == fallback ]]; then GLASS_PILL=0xb8161a24; fi
  fi
}
