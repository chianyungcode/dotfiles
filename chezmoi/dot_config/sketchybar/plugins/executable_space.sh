#!/bin/bash

# Rift runs the same script directly, outside SketchyBar's environment.
export PATH="/opt/homebrew/bin:${PATH}"

plugin_dir=$(dirname "$0")

subscribe() {
  local subscriptions event
  subscriptions=$(rift-cli subscribe list-cli) || return 1
  for event in workspace_changed windows_changed; do
    if [[ ${subscriptions} != *"$0"* || ${subscriptions} != *"${event}"* ]]; then
      rift-cli subscribe cli --event "${event}" --command "$0" >/dev/null || return 1
    fi
  done
}

# Keep the previous view if Rift is still starting or the query fails.
retry() {
  sketchybar --set space.1 update_freq=5
  exit 1
}

# Serialize read/modify/write when Rift sends several window events together.
# The lock is held on the script descriptor until this invocation exits.
exec 9<"$0"
lockf -s -t 2 9 || retry

front=""
sync_layout=1
case "${SENDER:-}:${RIFT_EVENT_TYPE:-}" in
  front_app_switched:*) front=${INFO:-}; sync_layout=0 ;;
  *:workspace_changed) sync_layout=0 ;;
  *:) subscribe || retry ;;
esac

set -o pipefail
rows=$(rift-cli query workspaces | jq -er --arg front "${front}" -f "${plugin_dir}/workspaces.jq") || retry
args=()
if ((sync_layout)); then
  # Use the actual item list, so a reload never reuses stale cached state.
  existing=$(sketchybar --query bar | jq -er '
    [.items[] | select(test("^space\\.[1-9]\\.app\\."))] | join("\n")
  ') || retry
  current=$'\n'${existing}$'\n'
  wanted=$'\n'
  visible=off
  [[ -n ${rows} ]] && visible=on
  args+=(--set space.1 update_freq=0 --set spaces_end drawing="${visible}"
         --set spaces_pill drawing="${visible}")
fi

# Always update highlight and labels in one batch, without hiding the whole bar.
visible_ids=" "
while IFS=$'\t' read -r -a fields; do
  [[ -n ${fields[0]:-} ]] || continue
  sid=${fields[0]}
  active=${fields[1]}
  focus=${fields[2]}
  name=${fields[3]}
  previous="space.${sid}"
  visible_ids+="${sid} "
  if [[ ${SENDER:-} != front_app_switched ]]; then
    args+=(--set "${previous}" background.drawing="${active}" icon.highlight="${active}" drawing=on)
  fi

  # Each pair is a stable item key and the original app identifier for its icon.
  for ((i = 4; i < ${#fields[@]}; i += 2)); do
    item="space.${sid}.app.${fields[i]}"
    if ((sync_layout)); then
      wanted+="${item}"$'\n'
      if [[ ${current} != *$'\n'"${item}"$'\n'* ]]; then
        args+=(--add item "${item}" left --move "${item}" after "${previous}"
               --set "${item}" padding_left=0 label.padding_left=3 label.padding_right=6
               click_script="${plugin_dir}/click.sh"
               icon=" " icon.width=19 icon.background.drawing=on
               icon.background.color=0x00000000 icon.background.image.drawing=on
               icon.background.image.scale=0.52 icon.background.image="app.${fields[i+1]}")
      fi
    fi
    args+=(--set "${item}")
    if [[ ${fields[i]} == "${focus}" ]]; then
      args+=(label="${name}" label.drawing=on)
    else
      args+=(label.drawing=off)
    fi
    if ((sync_layout)); then
      padding=0
      if ((i + 2 == ${#fields[@]})); then padding=6; fi
      args+=(padding_right="${padding}")
    fi
    previous=${item}
  done
done <<< "${rows}"

# Leaving an empty workspace changes visibility without a windows_changed event.
if [[ ${SENDER:-} != front_app_switched ]]; then
  for sid in {1..9}; do
    if [[ ${visible_ids} != *" ${sid} "* ]]; then
      args+=(--set "space.${sid}" drawing=off)
    fi
  done
fi

if ((sync_layout)); then
  while IFS= read -r item; do
    if [[ -n ${item} && ${wanted} != *$'\n'"${item}"$'\n'* ]]; then
      args+=(--remove "${item}")
    fi
  done <<< "${existing}"
fi

if ((${#args[@]})); then
  sketchybar "${args[@]}"
fi
