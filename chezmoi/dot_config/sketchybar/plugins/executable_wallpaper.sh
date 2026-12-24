#!/bin/bash

umask 077
export PATH="/opt/homebrew/bin:${PATH}"
plugin_dir=$(dirname "$0")
# shellcheck source=colors.sh
source "${plugin_dir}/../colors.sh"
cache="${TMPDIR:-$(getconf DARWIN_USER_TEMP_DIR)}/sketchybar-wallpaper"
mkdir -p "${cache}" || exit 1
[[ -O ${cache} && ! -L ${cache} ]] || exit 1
exec 9>"${cache}/lock"
# --update dispatches space_change before forced. Wait for that sample
# so the forced repaint of newly created items is not lost.
timeout=0
if [[ ${1:-} != --monitor || ${SENDER:-} == forced ]]; then timeout=2; fi
lockf -s -t "${timeout}" 9 || exit 0

# Compile only on first use or when the source changes.
helper="${cache}/wallpaper"
if [[ ! -x ${helper} || ${plugin_dir}/wallpaper.swift -nt ${helper} ]]; then
  /usr/bin/swiftc "${plugin_dir}/wallpaper.swift" -o "${helper}.new" &&
    mv -f "${helper}.new" "${helper}" && SENDER=forced
fi

# The item uses exec, so PPID is SketchyBar. Keep one watcher across reloads.
if [[ ${1:-} == --monitor && -x ${helper} ]]; then
  exec 7>"${cache}/watch.lock"
  if lockf -s -t 0 7; then
    store="${HOME}/Library/Application Support/com.apple.wallpaper/Store"
    SENDER=wallpaper_changed "${helper}" --watch "${store}" "${PPID}" "$0" 9>&- </dev/null >/dev/null &
  fi
  exec 7>&-
fi

samples=""
if [[ -x ${helper} ]]; then
  samples=$("${helper}" "${cache}/sample") || samples=""
fi
# Choose one palette before comparing samples so swapping the bright and
# dark sides of the wallpaper never triggers a redundant repaint.
case ${samples} in
  "light light") palette=light ;;
  "dark dark") palette=dark ;;
  "light dark"|"dark light") palette=mixed ;;
  *) palette=fallback ;;
esac
applied=""
if [[ -f ${cache}/applied ]]; then applied=$(<"${cache}/applied"); fi

# macOS can briefly expose an intermediate image or no file during a transition.
# Keep the last good palette and confirm changes on a later sample.
if [[ ${palette} == fallback && -n ${applied} ]]; then
  palette=${applied}
fi
# The config needs colors before creating items, even if Rift is not ready.
# Leave the applied state to the post-creation update.
if [[ ${1:-} == --initial ]]; then
  printf '%s\n' "${palette}"
  exit 0
fi
# Confirm only after a change. Release the lock while waiting so another
# wallpaper or Space change can cancel the candidate.
confirm_later() {
  local next
  case ${1:-} in
    --monitor|--changed) next=--confirm ;;
    --confirm) next=--final ;;
    *) exit 0 ;;
  esac
  exec 9>&-
  sleep 1
  SENDER=routine exec "$0" "${next}"
}
pending="${cache}/pending"
if [[ ${SENDER:-} == forced ]]; then
  # Reload recreated the items. Retry promptly if Rift is still starting.
  : > "${cache}/applied"
elif [[ -n ${applied} ]]; then
  if [[ ${palette} == "${applied}" ]]; then
    if [[ -s ${pending} ]]; then : > "${pending}"; fi
    # AppKit can lag behind the write to the wallpaper store.
    if [[ ${1:-} == --changed ]]; then confirm_later --changed; fi
    exit 0
  fi
  now=$(date +%s)
  candidate=""
  if [[ -s ${pending} ]]; then read -r since candidate < "${pending}"; fi
  if [[ ${candidate} != "${palette}" ]]; then
    printf '%s %s\n' "${now}" "${palette}" > "${pending}"
    confirm_later "${1:-}"
  fi
  # Only a scheduled check can confirm a candidate. Display and Space
  # events can arrive back-to-back while macOS is changing the image.
  if [[ ${SENDER:-} != routine ]] || ((now - since < 1)); then exit 0; fi
fi

# Serialize with space.sh so a switch cannot race the active-number lookup.
exec 8<"${plugin_dir}/space.sh"
lockf -s -t 2 8 || exit 0
active=$(rift-cli query workspaces | jq -er 'first(.[] | select(.is_active) | .name)') || active=""
if [[ ! ${active} =~ ^[1-9]$ ]]; then
  exec 8>&-
  confirm_later "${1:-}"
fi

# New Rift app items inherit the shared label colors from --default.
# SketchyBar enables a background when setting its color. Reset all nine
# backgrounds and restore only the active one in the same draw batch.
glass_palette "${palette}"
labels=(label.color="${TEXT_COLOR}" label.shadow.color="${SHADOW_COLOR}")
args=(--default "${labels[@]}"
      --set '/^space\.[1-9]/' "${labels[@]}"
      --set '/^space\.[1-9]$/' icon.color="${TEXT_MUTED}" icon.highlight_color="${TEXT_COLOR}"
        background.color="${GLASS_PILL_ACTIVE}" background.border_color="${GLASS_BORDER_ACTIVE}" background.drawing=off
      --set "space.${active}" background.drawing=on)

for item in spaces_pill clock status_pill network media_pill; do
  args+=(--set "${item}" background.color="${GLASS_PILL}" background.border_color="${GLASS_BORDER}")
done
for item in clock battery volume network media.toggle media.next; do
  args+=(--set "${item}" icon.color="${STATUS_ICON}" label.color="${TEXT_COLOR}"
         label.shadow.color="${SHADOW_COLOR}")
done
# Setting shadow.color also turns the shadow on. Keep media titles shadow-free.
args+=(--set media icon.color="${STATUS_ICON}" label.color="${TEXT_COLOR}" label.shadow.drawing=off)
sketchybar "${args[@]}" || exit 1
printf '%s\n' "${palette}" > "${cache}/applied"
: > "${pending}"
