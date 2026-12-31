#!/usr/bin/env bash

# ================================ WARNING ==================================== #
#                                                                               #
# This script only works with Hyprland compositor / Window manager for Wayland. #
#                                                                               #
# ================================ WARNING ==================================== #

set -euo pipefail

# Skip kanjuro if lock file exists
LOCK="${XDG_RUNTIME_DIR:-/run/user/$(id --user)}/wallpaper.lock"
[ -e "$LOCK" ] && exit 0

# Ignore disabled monitors and mirrors: awww has no output to draw on for those
monitor_names=$(hyprctl monitors all -j |
  jq --raw-output '.[] | select((.disabled | not) and .mirrorOf == "none") | .name')

for monitor in $monitor_names; do
  if ! img=$(kanumi list | shuf --head-count=1) || [ -z "$img" ]; then
    ntfy-toast.sh Kanumi \
      "Failed to switch wallpaper. Check your kanumi cfg" \
      art.png \
      'ntfy-kanumi-failed' \
      "/usr/share/sounds/freedesktop/stereo/dialog-information.oga" || true
    continue
  fi

  echo "$monitor"
  awww img --outputs "$monitor" --transition-type outer "$img" ||
    echo "Failed to set wallpaper on $monitor" >&2
done
