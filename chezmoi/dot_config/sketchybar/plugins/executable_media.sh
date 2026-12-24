#!/bin/bash

export PATH="/opt/homebrew/bin:${PATH}"
# A mouse event resets the item's update counter. Trigger one native scroll
# now, then disable future cycles without waiting for a mouse exit event.
case ${SENDER:-} in
  mouse.entered)
    sketchybar --set media scroll_texts=on --trigger media_scroll --set media scroll_texts=off
    exit $? ;;
  media_scroll) exit 0 ;;
esac

umask 077
cache="${TMPDIR:-$(getconf DARWIN_USER_TEMP_DIR 2>/dev/null || printf /tmp)}/sketchybar-media-$(id -u)"

# get returns one session, --bundle-id a list, and stream wraps it in payload.
# Use the same selection for the label and the subsequent artwork request.
media_record() {
  jq --unbuffered -Rr '
    def clean: strings | gsub("[[:space:]]+"; " ") | sub("^ "; "") | sub(" $"; "");
    def track:
      objects | select(.playing != null or (.playbackRate | type == "number"))
      | .active = (.playing == true or .playing == 1 or
          (.playing == null and .playbackRate > 0))
      | .label = ([(.title | clean), (.artist | clean)] | map(select(length > 0)) | join(" — "))
      | select(.label != "");
    # Session IDs and album metadata can change between stream and get.
    def cover_key: [.bundleIdentifier // "", (.title // "" | clean), (.artist // "" | clean)] | @base64;
    def sessions: if type == "array" then .[] else . end | track;
    try fromjson catch null
    | if type == "object" and has("payload") then .payload else . end
    | if . == null and (env.SENDER == "music_changed" or env.SENDER == "spotify_changed") then
        (env.INFO | try fromjson catch {}) |
        if .["Player State"] == "Playing" or .["Player State"] == "Paused" then
          {playing: (.["Player State"] == "Playing"), title: .Name, artist: .Artist}
        else null end
      else . end
    | if env.ART_KEY then
        first(sessions | select(cover_key == env.ART_KEY) | .artworkData | strings | select(length > 0))
      else
        [sessions] | (first(.[] | select(.active)) // .[0]) |
        if . == null then "" else
        [(if .active then "playing" else "paused" end),
         (if .supportedCommands == null or
             any(.supportedCommands[]?; .id == 4 and .enabled != false)
          then "on" else "off" end),
         (if .bundleIdentifier == "com.brave.Browser" then "brave" else "other" end),
         (if .title == "A site is playing media" then "-" else cover_key end),
         .label] | join("\t")
        end
      end
  '
}

# Make a square 2x thumbnail. Only the finished PNG is kept between tracks.
make_cover() (
  set -o pipefail
  export ART_KEY="${key}"
  tmp=$(mktemp -d "${cache}/build.XXXXXXXX") || exit 1
  trap 'rm -f "${tmp}/source" "${tmp}/square.png" "${tmp}/cover.png"; rmdir "${tmp}"' EXIT
  media-control get "$@" | media_record | base64 -D > "${tmp}/source" || exit 1
  [[ -s ${tmp}/source ]] || exit 1
  side=$(sips -g pixelWidth -g pixelHeight "${tmp}/source" |
    awk '/pixelWidth:/ {w=$2} /pixelHeight:/ {h=$2} END {print (w < h ? w : h)}') || exit 1
  [[ ${side} =~ ^[1-9][0-9]*$ ]] || exit 1
  sips -c "${side}" "${side}" -s format png "${tmp}/source" -o "${tmp}/square.png" >/dev/null &&
    sips -z 44 44 "${tmp}/square.png" -o "${tmp}/cover.png" >/dev/null &&
    mv -f "${tmp}/cover.png" "${cache}/cover.png"
)

show_media() (
  local playback=$1 next=$2 key=$3 label=$4 player=$5 toggle="󰏤"
  shift 5
  local fallback=(icon="󰝚" icon.width=dynamic icon.background.drawing=off)
  if [[ -z ${label} ]]; then
    sketchybar --set media_pill drawing=off --set media.toggle drawing=off \
      --set media.next drawing=off --set "${NAME}" drawing=off label=""
    exit
  fi
  [[ ${playback} == paused ]] && toggle="󰐊"
  local controls=(--set media_pill drawing=on --set media.toggle drawing=on icon="${toggle}"
                  --set media.next drawing="${next}" --set "${NAME}" label="${label}" drawing=on)
  if [[ ${key} == - ]] || ! mkdir -p "${cache}" || [[ -L ${cache} || ! -O ${cache} ]]; then
    sketchybar "${controls[@]}" "${fallback[@]}"
    exit
  fi

  # Stream and periodic refresh may arrive together. Share one cached cover.
  exec 9>"${cache}/lock"
  lockf -s -t 2 9 || exit
  local id last="" state="" retry=0 now refresh=0
  id=$(printf '%s' "${key}" | shasum -a 256 | cut -d' ' -f1)
  now=$(date +%s)
  if [[ -f ${cache}/state ]]; then
    read -r last state retry < "${cache}/state"
  fi
  if [[ ${id} != "${last}" ||
        ( ${state} == missing && now -ge retry ) ||
        ( ${state} == ready && ! -s ${cache}/cover.png ) ]]; then
    if make_cover "$@" 2>/dev/null ||
       { [[ ${player} == brave && $# == 0 ]] && make_cover --bundle-id=com.brave.Browser 2>/dev/null; }; then
      state=ready
      refresh=1
    else
      # Some players supply artwork a little later than the title.
      state=missing
    fi
    printf '%s %s %s\n' "${id}" "${state}" "$((now + 20))" > "${cache}/state"
  fi
  if [[ ${state} == ready ]]; then
    local image=(icon=" " icon.width=32 icon.background.drawing=on icon.background.image.drawing=on)
    if [[ ${refresh} == 1 || ${SENDER:-} != routine ]]; then
      image+=(icon.background.image="${cache}/cover.png")
    fi
    sketchybar "${controls[@]}" "${image[@]}"
  else
    sketchybar "${controls[@]}" "${fallback[@]}"
  fi
)

render_media() {
  media_record | while IFS= read -r record; do
    source_args=()
    # Prefer an active Brave session over stale paused metadata from another player.
    if [[ ${record} != playing$'\t'* ]]; then
      browser=$(media-control get --no-artwork --bundle-id=com.brave.Browser | media_record)
      if [[ -z ${record} || ${browser} == playing$'\t'* ]]; then
        source_args=(--bundle-id=com.brave.Browser)
        record=${browser}
      fi
    fi
    if [[ ${previous+x} && ${previous} == "${record}" ]]; then continue; fi
    previous=${record}
    IFS=$'\t' read -r playback next player key label <<< "${record}"
    show_media "${playback}" "${next}" "${key}" "${label}" "${player}" "${source_args[@]}"
  done
}

if [[ ${1:-} == stream ]]; then
  media-control stream --no-diff --no-artwork --debounce=150 | render_media
else
  { media-control get --no-artwork || echo null; } | render_media
  case "${SENDER:-}" in
    # The 30-second fallback also restarts a listener that exited.
    forced|system_woke|routine|"") ;;
    *) exit 0 ;;
  esac
  mkdir -p "${cache}" && [[ ! -L ${cache} && -O ${cache} ]] || exit 0
  lockf -s -t 0 "${cache}/stream.lock" "$0" stream </dev/null >/dev/null 2>&1 &
fi
