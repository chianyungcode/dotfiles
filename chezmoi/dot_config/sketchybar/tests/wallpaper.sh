#!/bin/bash
# ImageMagick is used only for generating synthetic test fixtures.
set -e
root=$(cd "$(dirname "$0")/.." && pwd)
startup() (
  CONFIG_DIR=${root}
  export TMPDIR="${tmp}" fixture="$1"
  sketchybar() { echo "$*"; }
  # shellcheck source=sketchybarrc
  source "${root}/sketchybarrc"
)
tmp=$(mktemp -d)
cache="${tmp}/sketchybar-wallpaper"
mkdir "${cache}"
trap 'rm -f "${tmp}"/{left,right,crop,dark}.png "${tmp}/probe" "${cache}"/{wallpaper,applied,sample,lock,pending}; rmdir "${cache}" "${tmp}"' EXIT
swiftc "${root}/plugins/wallpaper.swift" -o "${tmp}/probe"
# Two bursts of atomic replacements should produce just two callbacks.
mkdir "${tmp}/Store"
events=$(
  "${tmp}/probe" --watch "${tmp}/Store" "$$" /bin/echo &
  watcher=$!
  sleep 0.5
  for pass in 1 2; do
    echo "${pass}" > "${tmp}/Store/new"
    mv -f "${tmp}/Store/new" "${tmp}/Store/Index.plist"
    sleep 0.7
  done
  rm "${tmp}/Store/Index.plist"
  rmdir "${tmp}/Store"
  wait "${watcher}"
)
[[ ${events} == $'--changed\n--changed' ]] || exit 1
magick -size 1440x900 xc:black -fill white -draw 'rectangle 0,0 719,59' "${tmp}/left.png"
magick -size 1440x900 xc:white -fill black -draw 'rectangle 0,0 719,59' "${tmp}/right.png"
magick -size 1440x1440 xc:black -fill white -draw 'rectangle 0,270 1439,330' "${tmp}/crop.png"
magick -size 1440x900 xc:black "${tmp}/dark.png"

sample() {
  "${tmp}/probe" "${cache}/sample" "${tmp}/$1.png" 1440 "$2"
}
[[ $(sample left 900) == "light dark" ]] || exit 1
[[ $(sample right 900) == "dark light" ]] || exit 1
[[ $(sample crop 900) == "light light" ]] || exit 1
[[ $(sample crop 1440) == "dark dark" ]] || exit 1
[[ $(sample missing 900) == "fallback fallback" ]] || exit 1

# Pass a fixture to the real Swift sampler and capture the single bar command.
cat > "${cache}/wallpaper" <<'EOF'
#!/bin/bash
exec "$TMPDIR/probe" "$1" "$TMPDIR/$fixture.png" 1440 900
EOF
chmod +x "${cache}/wallpaper"
# Use the current wallpaper for the first frame, even with a stale cache or
# before Rift can return an active workspace.
echo dark > "${cache}/applied"
config=$(startup crop)
[[ ${config} == *"--set wallpaper drawing=off updates=on update_freq=30 "*"--monitor"* ]] || exit 1
[[ $(grep -o 'background.color=0x89f8fbff' <<< "${config}" | wc -l) -eq 5 ]] || exit 1
[[ ${config} == *"--default "*"label.color=0xff101827 "*"--set clock "*"icon.color=0xff192536 "* ]] || exit 1
[[ $(<"${cache}/applied") == dark ]] || exit 1
echo light > "${cache}/applied"
[[ $(startup missing) == *"--set spaces_pill "*"background.color=0x89f8fbff"* ]] || exit 1
[[ $(startup dark) == *"--set spaces_pill "*"background.color=0x70161a24"* ]] || exit 1
[[ $(startup right) == *"--set spaces_pill "*"background.color=0xb8161a24"* ]] || exit 1
render() {
  TMPDIR="${tmp}" SENDER="$1" fixture="$2" time="${3:-100}" sid="${4:-2}" /bin/bash -c '
    date() { echo "$time"; }
    rift-cli() {
      [[ $* == "query workspaces" && $sid != unavailable ]] || return 1
      jq -n --arg sid "$sid" \
        '\''[range(1;10) | {name:tostring, is_active:(tostring == $sid), windows:[]}]'\''
    }
    sketchybar() { echo "$*"; }
    source "$0"
  ' "${root}/plugins/wallpaper.sh"
}
check_pills() {
  local item
  for item in spaces_pill clock status_pill network media_pill; do
    [[ $bar == *"--set ${item} background.color=$1 background.border_color=$2"* ]] || exit 1
  done
}
# Both orientations of a split wallpaper use the same high-contrast glass.
# An existing two-sided cache must not prevent the first unified repaint.
echo "dark light" > "${cache}/applied"
[[ -z $(render routine right 90) ]] || exit 1
bar=$(render routine right 91)
check_pills 0xb8161a24 0x56ffffff
[[ ${bar} == "--default label.color=0xffffffff "*"--set media.next icon.color=0xf5ebf4ff label.color=0xffffffff"* ]] || exit 1
[[ -z $(render routine left 92) && -z $(render routine left 93) ]] || exit 1
[[ $(render forced left) == "${bar}" ]] || exit 1
bar=$(render forced crop)
check_pills 0x89f8fbff 0xb0ffffff
[[ ${bar} == "--default label.color=0xff101827 "*"--set media.next icon.color=0xff192536 label.color=0xff101827"* ]] || exit 1
[[ ${bar} != *" drawing="* && ${bar} != *"--reload"* && ${bar} != *$'\n'* ]] || exit 1
# background.color enables drawing implicitly. The reset must follow the color.
[[ ${bar} == *'--set /^space\.[1-9]$/ '*'background.color=0x35162538 '*'background.drawing=off --set space.2 background.drawing=on '* ]] || exit 1
[[ $(grep -o 'background.drawing=on' <<< "${bar}" | wc -l) -eq 1 ]] || exit 1
[[ ${bar} == *"--set media icon.color="*"label.shadow.drawing=off" ]] || exit 1
[[ -z $(render routine crop) ]] || exit 1
[[ -z $(render space_change crop) ]] || exit 1
[[ -z $(render display_change crop) ]] || exit 1
[[ $(render forced crop) == "${bar}" ]] || exit 1
# --update also sends space_change. A concurrent sample must not swallow
# the forced repaint when the previous session cached the same palette.
contended=$(
  exec 7>"${cache}/lock"
  lockf -s -t 0 7 || exit 1
  (exec 7>&-; render forced crop) &
  pid=$!
  sleep 0.25
  exec 7>&-
  wait "${pid}"
)
[[ ${contended} == "${bar}" ]] || exit 1
# Ignore transient failures, and discard a candidate if the old image returns.
[[ -z $(render routine right 100) ]] || exit 1
[[ -z $(render display_change right 101) ]] || exit 1
[[ -z $(render routine crop 102) ]] || exit 1
[[ -z $(render routine right 103) ]] || exit 1
[[ -z $(render routine missing 104) ]] || exit 1
# A regular sample one second later confirms the change. A burst of
# display/space events must not count as the second scheduled reading.
[[ -z $(render wallpaper_changed dark 110) ]] || exit 1
[[ -z $(render space_change dark 110) ]] || exit 1
bar=$(render routine dark 111 7)
[[ -z $(render routine dark 112) ]] || exit 1
[[ ${bar} == *"background.drawing=off --set space.7 background.drawing=on "* ]] || exit 1
check_pills 0x70161a24 0x56ffffff
[[ ${bar} == *"--set network icon.color=0xf5ebf4ff label.color=0xffffffff"* ]] || exit 1
[[ -z $(render routine missing 120) ]] || exit 1
[[ $(render forced missing 125 7) == "${bar}" ]] || exit 1
[[ -z $(render forced dark 130 unavailable) ]] || exit 1
[[ $(render routine dark 135 7) == "${bar}" ]] || exit 1
: > "${cache}/applied"
[[ $(render forced missing) == *"--set spaces_pill background.color=0xb8161a24"* ]] || exit 1
echo "Wallpaper checks passed"
