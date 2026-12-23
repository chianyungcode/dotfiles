#!/bin/bash
# Run with /bin/bash tests/status.sh without changing the live bar.
set -e
CONFIG_DIR="$(cd "$(dirname "$0")/.." && pwd)"
sketchybar() { echo "$*"; }
pmset() { printf "Now drawing from '%s Power'\nInternalBattery %s%%;\n" "${power}" "${level}"; }

# shellcheck source=sketchybarrc
config=$(source "${CONFIG_DIR}/sketchybarrc")
[[ ${config} == *"label.font=Paper Mono:Medium:"*"icon.font=Paper Mono:SemiBold:"* ]]
for item in clock battery volume media; do
  [[ ${config} == *"--set ${item} icon.font=Hack Nerd Font:Regular:17.0"* ]]
done
[[ ${config} == *"icon=󰅐"* ]]
[[ ${config} == *"--add item battery right"*"--add item network right"*"update_freq=2"*"icon.y_offset=6"*"label.y_offset=-6"*"--add item media right"* ]]
clock=$(
  date() { command date -j -f '%Y-%m-%d %H:%M' '2026-12-23 16:59' "$@"; }
  NAME=clock
  # shellcheck source=plugins/clock.sh
  source "${CONFIG_DIR}/plugins/clock.sh"
)
[[ ${clock} == '--set clock label=Wed, 23/12 16:59' ]]
[[ ${config} == *"--add item media right"*"drawing=off updates=on"*"label.max_chars=17 scroll_texts=on"* ]]
[[ ${config} == *"--add bracket media_pill media media.toggle media.next"* ]]
for item in media media.toggle media.next; do
  settings=${config#*"--set ${item} "}
  [[ ${settings%% --*} == *"click_script=${CONFIG_DIR}/plugins/click.sh"* ]]
done
[[ ${config} == *"--default "*"label.shadow.drawing=on"*"--set media "*"label.shadow.drawing=off"*"--subscribe media "* ]]
[[ ${config%%--set media *} != *"label.shadow.drawing=off"* ]]

[[ ${config} == *"--set media "*"update_freq=5 "*"--subscribe media system_woke"* ]]

[[ ${config} == *"icon.background.image.scale=0.5"*"icon.background.image.corner_radius=5"* ]]
test_dir=$(mktemp -d)
export TMPDIR="${test_dir}"
cache="${TMPDIR}/sketchybar-media-$(id -u)"
trap 'rm -f "${cache}/cover.png" "${cache}/state" "${cache}/lock" "${test_dir}/calls" "${test_dir}/sketchybar-network"; rmdir "${cache}" "${test_dir}"' EXIT

# Stub the player and listener so the tests never read personal media or start a daemon.
lockf() { :; }
media-control() {
  case "$*" in
    "get"|"get --bundle-id=com.brave.Browser")
      echo "$*" >> "${test_dir}/calls"
      printf '%s\n' "${artwork:-null}" ;;
    "get --no-artwork --bundle-id=com.brave.Browser")
      printf '%s\n' "${brave:-[]}" ;;
    "get --no-artwork"|"stream --no-diff --no-artwork --debounce=150")
      printf '%s\n' "${fixture}" ;;
    *) return 1 ;;
  esac
}

check_media() {
  local fixture=$1 result expected="" line
  # shellcheck source=plugins/media.sh
  result=$(NAME=media; source "${CONFIG_DIR}/plugins/media.sh" "${3:-}")
  while IFS= read -r line; do
    if [[ ${line} == *"drawing=off"* ]]; then
      expected+="--set media_pill drawing=off --set media.toggle drawing=off --set media.next drawing=off ${line}"
    else
      expected+="--set media_pill drawing=on --set media.toggle drawing=on icon=${button:-󰏤} "
      expected+="--set media.next drawing=${skip:-on} ${line} ${expected_fallback}"
    fi
    expected+=$'\n'
  done <<< "$2"
  [[ ${result} == "${expected%$'\n'}" ]]
}

expected_fallback='icon=󰝚 icon.width=dynamic icon.background.drawing=off'
check_media '{"playing":true,"title":"One","artist":"Two"}' '--set media label=One — Two drawing=on'
check_media '{"playing":true,"title":"A & B\nLive"}' '--set media label=A & B Live drawing=on'
button=󰐊 check_media '{"playing":false,"title":"One"}' '--set media label=One drawing=on'
skip=off check_media '{"playing":true,"title":"Live","supportedCommands":[{"id":2,"enabled":true}]}' '--set media label=Live drawing=on'
check_media '{"playing":true,"title":"Queue","supportedCommands":[{"id":4,"enabled":true}]}' '--set media label=Queue drawing=on'
check_media '{"playing":true,"title":" "}' '--set media drawing=off label='
check_media 'null' '--set media drawing=off label='
check_media 'invalid' '--set media drawing=off label='
brave='[{"playing":false,"title":"Old"},{"playing":true,"title":"YouTube","artist":"Channel"}]'
SENDER=routine check_media 'null' '--set media label=YouTube — Channel drawing=on'
check_media '{"playing":false,"title":"Old"}' '--set media label=YouTube — Channel drawing=on'
check_media '{"payload":{}}' '--set media label=YouTube — Channel drawing=on' stream
check_media '{"playing":1,"title":"Music"}' '--set media label=Music drawing=on'
brave='[{"playbackRate":1,"title":"Live"}]'
check_media 'null' '--set media label=Live drawing=on'
brave='[{"playing":false,"playbackRate":1,"title":"Paused"}]'
button=󰐊 check_media 'null' '--set media label=Paused drawing=on'
brave='[]'
SENDER=music_changed INFO='{"Player State":"Paused","Name":"Song"}' button=󰐊 \
  check_media 'null' '--set media label=Song drawing=on'
SENDER=music_changed INFO='{"Player State":"Stopped","Name":"Song"}' \
  check_media 'null' '--set media drawing=off label='
SENDER=music_changed INFO='{"Player State":"Playing","Name":"Song","Artist":"Artis"}' \
  check_media 'null' '--set media label=Song — Artis drawing=on'
SENDER=spotify_changed INFO='{"Player State":"Paused"}' \
  check_media '{"playing":true,"title":"Browser"}' '--set media label=Browser drawing=on'

check_media '{"payload":{"playing":true,"title":"One","artist":"Two"}}
{"payload":{"playing":true,"title":"One","artist":"Two"}}
{"payload":{"playing":false}}
{"payload":{"playing":true,"title":"Next"}}
{"payload":null}' '--set media label=One — Two drawing=on
--set media drawing=off label=
--set media label=Next drawing=on
--set media drawing=off label=' stream

# A tiny PNG exercises the real base64 decoder and macOS image resizer.
png='iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII='
fixture='{"playing":true,"title":"Cover","artist":"Artist"}'
artwork="${fixture%?},\"artworkData\":\"${png}\"}"
export NAME=media SENDER=routine
render_cover() (
  # shellcheck source=plugins/media.sh
  source "${CONFIG_DIR}/plugins/media.sh"
)
bar=$(render_cover)
[[ ${bar} == *"label=Cover — Artist drawing=on"*"icon.background.image=${cache}/cover.png" ]]
size=$(sips -g pixelWidth -g pixelHeight "${cache}/cover.png")
[[ ${size} == *"pixelWidth: 44"*"pixelHeight: 44"* ]]
count=$(wc -l < "${test_dir}/calls")
bar=$(render_cover)
[[ ${bar} == *"icon.background.drawing=on"* && ${bar} != *"icon.background.image="* ]]
bar=$(SENDER=forced render_cover)
[[ ${bar} == *"icon.background.image=${cache}/cover.png"* ]]
bar=$(fixture='{"playing":false,"title":"Cover","artist":"Artist"}' render_cover)
[[ ${bar} == *"media.toggle drawing=on icon=󰐊"*"label=Cover — Artist drawing=on"*"icon.background.drawing=on"* ]]
[[ $(wc -l < "${test_dir}/calls") == "${count}" ]]

# Never show the previous cover on a changed track or in a private session.
check_media '{"playing":true,"title":"Next"}' '--set media label=Next drawing=on'
count=$(wc -l < "${test_dir}/calls")
check_media '{"playing":true,"title":"A site is playing media"}' '--set media label=A site is playing media drawing=on'
[[ $(wc -l < "${test_dir}/calls") == "${count}" ]]
artwork='{"playing":true,"title":"Bad","artworkData":"bad"}'
check_media '{"playing":true,"title":"Bad"}' '--set media label=Bad drawing=on'
brave='[{"playing":true,"title":"Video"}]'
artwork='[{"playing":true,"title":"Video","artworkData":"'"${png}"'"}]'
bar=$(fixture=null render_cover)
[[ ${bar} == *"label=Video drawing=on"*"icon.background.image=${cache}/cover.png" ]]
[[ $(tail -1 "${test_dir}/calls") == 'get --bundle-id=com.brave.Browser' ]]

check_status() {
  local NAME=$1 level=$2 expected=$3 power=${4:-Battery}
  local result
  # shellcheck disable=SC1090
  result=$(SENDER=volume_change INFO="${level}" source "${CONFIG_DIR}/plugins/${NAME}.sh")
  [[ ${result} == "--set ${NAME} icon=${expected} label=${level}%" ]]
}

check_status battery 100 󰁹
check_status battery 60 󱊣
check_status battery 30 󱊢
check_status battery 10 󱊡
check_status battery 9 󰂎
check_status battery 52 󰂄 AC
check_status volume 60 󰕾
check_status volume 30 󰖀
check_status volume 1 󰕿
check_status volume 0 󰝟

# Only link counters count. Exclude address rows and VPN copies of traffic.
network_sample() (
  NAME=network
  now=$1 rx=$2 tx=$3
  date() { echo "${now}"; }
  netstat() {
    echo "Name Mtu Network Address Ipkts Ierrs Ibytes Opkts Oerrs Obytes Coll"
    echo "en0 1500 <Link#4> mock 1 0 ${rx} 1 0 ${tx} 0"
    echo "en0 1500 test mock 1 0 ${rx} 1 0 ${tx} 0"
    echo "utun0 1500 <Link#5> 1 0 ${rx} 1 0 ${tx} 0"
  }
  # shellcheck source=plugins/network.sh
  source "${CONFIG_DIR}/plugins/network.sh"
)
unknown='--set network icon=↓    — KB/s label=↑    — KB/s'
[[ $(network_sample 100 5000000000 1000000) == "${unknown}" ]]
[[ $(network_sample 102 5003000000 1250000) == '--set network icon=↓  1.5 MB/s label=↑  125 KB/s' ]]
[[ $(network_sample 105 5003000000 1250000) == '--set network icon=↓    0 KB/s label=↑    0 KB/s' ]]
[[ $(network_sample 107 0 0) == "${unknown}" ]]
[[ $(SENDER=system_woke network_sample 109 900000 800000) == "${unknown}" ]]
[[ $(network_sample 112 906000 830000) == '--set network icon=↓  2.0 KB/s label=↑   10 KB/s' ]]
echo "Status checks passed"
