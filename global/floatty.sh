#!/usr/bin/env bash

wm_class_suffix="$1"
shift

full_wm_class="floater-kitty-$wm_class_suffix"

# prevent multiple floater-kitty-<FOO> windows to be opened at the same time
hyprctl clients -j |
  jq --exit-status --arg wm_class "$full_wm_class" \
    'any(.[]; .class == $wm_class)' >/dev/null 2>&1 &&
  {
    ntfy-toast.sh 'floater-kitty' "⚠️ Floater already opened!" kitty "$wm_class_suffix" "$HOME/Music/sounds/nope.wav"
    exit 1
  }

if [[ -n "$FLOATTY_CAPTURE_OUTPUT" ]]; then
  tmpfile="$(mktemp)"
  trap 'rm -f "$tmpfile"' EXIT

  kitty --class "$full_wm_class" sh -c "$* > \"$tmpfile\""

  if [[ -s "$tmpfile" ]]; then
    cat "$tmpfile"
  fi
elif [[ -n "$FLOATTY_FONT_SIZE" ]]; then
  kitty --override font_size="$FLOATTY_FONT_SIZE" --class "$full_wm_class" sh -c "$*"
else
  kitty --class "$full_wm_class" sh -c "$*"
fi
