#!/usr/bin/env bash

wm_class_suffix="$1"
shift

full_wm_class="floater-kitty-$wm_class_suffix"

# if a floater-kitty-<FOO> window already exists, bring it to the active workspace
existing_address="$(
  hyprctl clients -j |
    jq --raw-output --arg wm_class "$full_wm_class" \
      'first(.[] | select(.class == $wm_class) | .address) // empty'
)"

if [[ -n "$existing_address" ]]; then
  active_workspace_id="$(hyprctl activeworkspace -j | jq --raw-output '.id')"

  hyprctl eval "
    hl.dispatch(hl.dsp.window.move({
      workspace = '${active_workspace_id}',
      follow = false,
      window = 'address:${existing_address}',
    }))
    hl.dispatch(hl.dsp.focus({ window = 'address:${existing_address}' }))
  " >/dev/null

  exit 0
fi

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
