#!/bin/bash

export PATH="/opt/homebrew/bin:${PATH}"
[[ ${BUTTON:-left} == left ]] || exit 0
case "${NAME:-}" in
  media|media.toggle) media-control toggle-play-pause; exit $? ;;
  media.next) media-control next-track; exit $? ;;
  space.[1-9]|space.[1-9].app.*) ;;
  *) exit 0 ;;
esac

# Resolve at click time. An icon can outlive any one of the app's windows.
target=$(rift-cli query workspaces | jq -er --arg item "${NAME}" '
  .[] | ("space." + .name) as $space
  | if $item == $space then [.index, .is_active, "-"]
    elif ($item | startswith($space + ".app.")) then
      [.windows[]
       | ((.bundle_id | select(. != "")) // .app_name) as $app
       | select($item == $space + ".app." + ($app | @uri))] as $matches
      | (first($matches[] | select(.is_focused)) // $matches[0]) as $window
      | select($window.id != null)
      | [.index, .is_active, ($window.id | tojson)]
    else empty end
  | @tsv
') || exit 0
IFS=$'\t' read -r index active window <<< "${target}"
[[ ${index} =~ ^[0-9]+$ ]] || exit 1

# Rift ignores focus requests on an inactive workspace.
if [[ ${active} != true ]]; then
  rift-cli execute workspace switch "${index}" || exit 1
fi
if [[ ${window} != - ]]; then
  rift-cli execute window focus --window-id "${window}"
fi
