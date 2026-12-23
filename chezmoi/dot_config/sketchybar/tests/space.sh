#!/bin/bash
# Run with /bin/bash tests/space.sh. No access to live windows or the bar.
set -e
plugin="$(cd "$(dirname "$0")/../plugins" && pwd)/space.sh"

# Every digit gets the same circular highlight, including the narrower 1.
config=$(
  CONFIG_DIR="$(dirname "${plugin}")/.."
  sketchybar() { echo "$*"; }
  # shellcheck source=sketchybarrc
  source "${CONFIG_DIR}/sketchybarrc"
)
for sid in {1..9}; do
  item=$(grep -F -- "--add item space.${sid} left " <<< "${config}")
  [[ ${item} == *"click_script="*"/plugins/click.sh"* ]]
  for prop in icon.width=24 icon.align=center icon.padding_left=0 icon.padding_right=0 background.height=24 background.corner_radius=12; do
    [[ " ${item} " == *" ${prop} "* ]]
  done
done

[[ ${config} != *"--add item front_app "* ]]
[[ ${config} == *"--subscribe space.1 "*"front_app_switched"* ]]

[[ ${config} == *"--add bracket spaces_pill "*"spaces_end --set spaces_pill drawing=off"* ]]

# The glass bracket belongs to sketchybarrc and survives every plugin update.
assert_no_rebuild() {
  [[ ${bar} != *"--remove"* && ${bar} != *"--add"* && ${bar} != *"--move"* ]]
  [[ ${bar} != *"icon.background.image"* ]]
}

render() {
  /bin/bash -c '
    rift-cli() {
      case "$*" in
        "subscribe list-cli") echo "workspace_changed $0" ;;
        "subscribe cli --event windows_changed --command $0") subscribed=yes ;;
        "query workspaces") [[ $RIFT_EVENT_TYPE || $subscribed || $SENDER == front_app_switched ]] && echo "$fixture" ;;
        *) return 1 ;;
      esac
    }
    sketchybar() {
      if [[ "$*" == "--query bar" ]]; then
        printf "%s\n" "$snapshot"
      else
        echo "$*"
      fi
    }
    source "$0"
  ' "${plugin}"
}

export snapshot='{"items":["space.1","space.2","spaces_end","spaces_pill","media"]}'
export RIFT_EVENT_TYPE="" RIFT_WORKSPACE_NAME=""
export fixture='[
  {"index":1,"name":"2","is_active":true,"windows":[
    {"bundle_id":"app.zen-browser.zen","app_name":"Zen Browser"},
    {"bundle_id":"com.brave.Browser","app_name":"Brave Browser"},
    {"bundle_id":"app.zen-browser.zen","app_name":"Zen Browser","is_focused":true}]},
  {"index":0,"name":"1","is_active":false,"windows":[]}
]'
bar=$(render)
[[ ${bar} != *"space.1 drawing=on"* ]]
[[ ${bar} == *"space.2 background.drawing=true icon.highlight=true drawing=on"* ]]
[[ ${bar} == *"image=app.app.zen-browser.zen"*"label=Zen Browser label.drawing=on"*"image=app.com.brave.Browser"* ]]
[[ ${bar} == *"--move space.2.app.com.brave.Browser after space.2.app.app.zen-browser.zen"* ]]
[[ $(grep -o 'click_script=[^ ]*/click.sh' <<< "${bar}" | wc -l) -eq 2 ]]
[[ ${bar} == *"--set spaces_pill drawing=on"* && ${bar} != *"--remove"* ]]
[[ $(grep -o -- "--add item" <<< "${bar}" | wc -l) -eq 2 ]]

# A second window from the same application does not add another icon.
export snapshot='{"items":["space.2.app.app.zen-browser.zen","space.2.app.com.brave.Browser","spaces_pill","clock"]}'
bar=$(RIFT_EVENT_TYPE=windows_changed render)
assert_no_rebuild

# Inserting Zen before an existing Brave icon must not recreate Brave.
bar=$(snapshot='{"items":["space.2.app.com.brave.Browser","spaces_pill"]}' RIFT_EVENT_TYPE=windows_changed render)
[[ ${bar} == *"--move space.2.app.app.zen-browser.zen after space.2 "* ]]
[[ ${bar} != *"--remove"* && ${bar} != *"image=app.com.brave.Browser"* ]]

bar=$(SENDER=front_app_switched INFO="Brave Browser" render)
assert_no_rebuild
[[ ${bar} == *"label.drawing=off --set space.2.app.com.brave.Browser label=Brave Browser label.drawing=on"* ]]
bar=$(SENDER=front_app_switched INFO="Zen Browser" render)
assert_no_rebuild
[[ ${bar} == *"--set space.2.app.app.zen-browser.zen label=Zen Browser label.drawing=on"* ]]

# Moving just Brave to workspace 3 preserves the Zen icon and the bracket.
RIFT_EVENT_TYPE=windows_changed
fixture='[
  {"index":1,"name":"2","is_active":true,"windows":[{"bundle_id":"app.zen-browser.zen"}]},
  {"index":2,"name":"3","is_active":false,"windows":[{"bundle_id":"com.brave.Browser"}]}
]'
bar=$(render)
[[ ${bar} == *"--remove space.2.app.com.brave.Browser"* ]]
[[ ${bar} == *"--add item space.3.app.com.brave.Browser left"*"image=app.com.brave.Browser"* ]]
[[ ${bar} != *"image=app.app.zen-browser.zen"* && ${bar} != *"--remove space.2.app.app.zen-browser.zen"* ]]
[[ ${bar} != *"--remove spaces_pill"* && ${bar} != *"--remove clock"* ]]

# Closing the last window leaves the active number and its glass pill visible.
# Bash 3.2 does not apply set -e to a failed [[ ... ]] by itself.
expect_bar() {
  [[ ${bar} == *"$1"* ]] || { echo "Missing bar update: $1" >&2; exit 1; }
}
fixture='[{"index":2,"name":"3","is_active":true,"windows":[]}]'
bar=$(render)
expect_bar "spaces_end drawing=on --set spaces_pill drawing=on"
expect_bar "--set space.3 background.drawing=true icon.highlight=true drawing=on"
[[ ${bar} != *"--add "* ]] || exit 1
[[ ${bar} != *"label.drawing=on"* && ${bar} != *"--remove spaces_pill"* ]]

# A workspace switch alone must update number visibility without rebuilding icons.
RIFT_EVENT_TYPE=workspace_changed
RIFT_WORKSPACE_NAME=3
fixture='[
  {"index":0,"name":"1","is_active":false,"windows":[{"app_name":"Editor"}]},
  {"index":1,"name":"2","is_active":false,"windows":[]},
  {"index":2,"name":"3","is_active":true,"windows":[]}
]'
bar=$(render)
assert_no_rebuild
expect_bar "--set space.1 background.drawing=false icon.highlight=false drawing=on"
expect_bar "--set space.2 drawing=off"
expect_bar "--set space.3 background.drawing=true icon.highlight=true drawing=on"
[[ ${bar} != *"space.3.app."* ]] || exit 1

RIFT_WORKSPACE_NAME=2
fixture='[
  {"index":0,"name":"1","is_active":false,"windows":[{"app_name":"Editor"}]},
  {"index":1,"name":"2","is_active":true,"windows":[]},
  {"index":2,"name":"3","is_active":false,"windows":[]}
]'
bar=$(render)
assert_no_rebuild
expect_bar "--set space.2 background.drawing=true icon.highlight=true drawing=on"
expect_bar "--set space.3 drawing=off"

RIFT_WORKSPACE_NAME=9
fixture='[
  {"index":8,"name":"9","is_active":true,"windows":[{"app_name":"Test Browser","is_focused":true}]},
  {"index":0,"name":"1","is_active":false,"windows":[{"app_name":"Editor","is_focused":true}]}
]'
bar=$(render)
assert_no_rebuild
[[ ${bar} == *"--set space.9 background.drawing=true icon.highlight=true"* ]]
expect_bar "--set space.2 drawing=off"
[[ ${bar} != *"spaces_pill"* && ${bar} != *"spaces_end"* ]]
[[ ${bar} == *"--set space.9.app.Test%20Browser label=Test Browser label.drawing=on"* ]]
[[ ${bar} != *"label=Editor"* ]]

RIFT_WORKSPACE_NAME=1
fixture='[
  {"index":8,"name":"9","is_active":false,"windows":[{"app_name":"Test Browser","is_focused":true}]},
  {"index":0,"name":"1","is_active":true,"windows":[{"app_name":"Editor","is_focused":true}]}
]'
bar=$(render)
[[ ${bar} == *"--set space.1.app.Editor label=Editor label.drawing=on"* ]]
[[ ${bar} != *"label=Test Browser"* ]]
assert_no_rebuild
[[ ${bar} == *"--set space.9 background.drawing=false icon.highlight=false"* ]]

RIFT_EVENT_TYPE=""
if bar=$(snapshot='' render); then exit 1; fi
[[ ${bar} == "--set space.1 update_freq=5" ]]
fixture=''
if bar=$(render); then exit 1; fi
[[ ${bar} == "--set space.1 update_freq=5" ]]
echo "Workspace checks passed"
