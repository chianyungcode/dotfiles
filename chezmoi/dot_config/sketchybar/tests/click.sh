#!/bin/bash
# Exercise click dispatch without controlling the user's windows or player.
set -e
plugin="$(cd "$(dirname "$0")/../plugins" && pwd)/click.sh"
[[ -x ${plugin} ]]

# The #892 build needs a lower resting level when the native menu is visible.
render_config() (
  CONFIG_DIR="$(dirname "${plugin}")/.."
  sketchybar() { echo "$*"; }
  # shellcheck source=sketchybarrc
  source "${CONFIG_DIR}/sketchybarrc"
)
config=$(SKETCHYBAR_TOPMOST="" render_config)
[[ ${config%%$'\n'*} == "--bar "*" topmost=on "* ]]
config=$(SKETCHYBAR_TOPMOST=off render_config)
[[ ${config%%$'\n'*} == "--bar "*" topmost=off "* ]]

click() (
  NAME=$1 BUTTON=${2:-left}
  media-control() { echo "media-control $*"; }
  rift-cli() {
    case "$*" in
      "query workspaces")
        echo '[
          {"name":"1","index":0,"is_active":true,"windows":[
            {"bundle_id":"app.browser","id":{"pid":1,"idx":1}},
            {"bundle_id":"app.browser","id":{"pid":1,"idx":2},"is_focused":true}]},
          {"name":"3","index":2,"is_active":false,"windows":[
            {"bundle_id":"app.browser","id":{"pid":1,"idx":3}},
            {"app_name":"Test Browser","id":{"pid":2,"idx":4}}]}
        ]' ;;
      *) echo "$*" ;;
    esac
  }
  # shellcheck source=plugins/click.sh
  source "${plugin}"
)

[[ $(click space.3) == 'execute workspace switch 2' ]]
[[ -z $(click space.1) ]]
[[ $(click space.1.app.app.browser) == 'execute window focus --window-id {"pid":1,"idx":2}' ]]
[[ $(click space.3.app.app.browser) == 'execute workspace switch 2
execute window focus --window-id {"pid":1,"idx":3}' ]]
[[ $(click space.3.app.Test%20Browser) == 'execute workspace switch 2
execute window focus --window-id {"pid":2,"idx":4}' ]]
[[ -z $(click space.3.app.closed) ]]
[[ $(click media) == 'media-control toggle-play-pause' ]]
[[ $(click media.toggle) == 'media-control toggle-play-pause' ]]
[[ $(click media.next) == 'media-control next-track' ]]
[[ -z $(click media.next right) ]]
echo "Click checks passed"
