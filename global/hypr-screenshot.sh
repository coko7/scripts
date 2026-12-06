#!/usr/bin/env bash
# Screenshot → annotate with satty. Adapted from basecamp/omarchy.
# Usage: screenshot [region|monitor]
#   region   drag a region, or click a window to grab it
#   monitor  focused monitor

set -o nounset -o pipefail

readonly MODE="${1:-region}"

notify_error() {
  notify-send --urgency=critical --expire-time=3000 --app-name=screenshot "Screenshot" "$1"
}

case "$MODE" in
region | monitor) ;;
*)
  printf 'Usage: %s [region|monitor]\n' "${0##*/}" >&2
  exit 2
  ;;
esac

# Pressing the keybind again while selecting cancels the selection.
if pkill --exact slurp; then
  exit 0
fi

for cmd in grim slurp jq hyprctl satty wl-copy; do
  if ! command -v "$cmd" >/dev/null; then
    notify_error "Missing dependency: $cmd"
    exit 1
  fi
done

pictures_dir="$(xdg-user-dir PICTURES 2>/dev/null || printf '%s' "$HOME/Pictures")"
output_dir="${SCREENSHOT_DIR:-$pictures_dir/Screenshots}"

if ! mkdir --parents -- "$output_dir"; then
  notify_error "Cannot create $output_dir"
  exit 1
fi

tmp="$(mktemp --tmpdir screenshot-XXXXXX.png)"
freeze_pid=""

unfreeze() {
  if [[ -n "$freeze_pid" ]]; then
    kill "$freeze_pid" 2>/dev/null
    freeze_pid=""
  fi
}

cleanup() {
  unfreeze
  rm --force -- "$tmp"
}
trap cleanup EXIT

freeze() {
  command -v hyprpicker >/dev/null || return 0
  hyprpicker --render-inactive --no-zoom &
  freeze_pid=$!
  sleep 0.1 # let the overlay appear before slurp starts
}

# One "x,y wxh" line per visible window (active + special workspace on every monitor).
window_boxes() {
  local workspaces
  workspaces="$(hyprctl monitors -j | jq --compact-output '[.[] | .activeWorkspace.id, .specialWorkspace.id]')"
  hyprctl clients -j | jq --raw-output --argjson ws "$workspaces" '
    .[]
    | select(.mapped and (.hidden | not))
    | select(.workspace.id as $id | $ws | index($id))
    | "\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])"'
}

case "$MODE" in
region)
  freeze
  geometry="$(window_boxes | slurp)" || exit 0
  grim -g "$geometry" "$tmp"
  unfreeze
  ;;
monitor)
  monitor="$(hyprctl monitors -j | jq --raw-output '.[] | select(.focused) | .name')"
  grim -o "$monitor" "$tmp"
  ;;
esac

[[ -s "$tmp" ]] || exit 0

satty --filename "$tmp" \
  --output-filename "$output_dir/screenshot-%Y-%m-%d_%H-%M-%S.png" \
  --copy-command wl-copy \
  --actions-on-enter save-to-clipboard \
  --save-after-copy \
  --early-exit
