#!/usr/bin/env bash

usage() {
  cat <<EOF
Usage: ${0##*/} [options] <class-suffix> <command...>

Open <command> in a floating kitty window with class floater-kitty-<class-suffix>.
If that window already exists, move it to the active workspace and focus it.

Options:
  --center            Center the command's output and wait for a key
  --capture           Print the command's stdout after the window closes
  --font-size <size>  Override kitty's font size
  --help              Show this help

Env defaults: FLOATTY_CENTER, FLOATTY_CAPTURE_OUTPUT, FLOATTY_FONT_SIZE
EOF
}

# TODO: set path to center script here
center_script="$HOME/.local/scripts/global/center-term-output.sh"

center="${FLOATTY_CENTER:-}"
capture="${FLOATTY_CAPTURE_OUTPUT:-}"
font_size="${FLOATTY_FONT_SIZE:-}"

while [[ "${1:-}" == --* ]]; do
  case "$1" in
  --center)
    center=1; shift
    ;;
  --capture)
    capture=1; shift
    ;;
  --font-size=*)
    font_size="${1#*=}"; shift
    ;;
  --font-size)
    if [[ -z "${2:-}" ]]; then
      echo "Error: --font-size needs a value" >&2
      exit 1
    fi
    font_size="$2"; shift 2
    ;;
  --help)
    usage; exit 0
    ;;
  --)
    shift; break
    ;;
  *)
    echo "Error: unknown option '$1'" >&2
    usage >&2; exit 1
    ;;
  esac
done

if (($# < 2)); then
  usage >&2
  exit 1
fi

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

kitty_args=(--class "$full_wm_class")
if [[ -n "$font_size" ]]; then
  kitty_args+=(--override "font_size=$font_size")
fi

if [[ -n "$capture" ]]; then
  if [[ -n "$center" ]]; then
    echo "Warning: --center is ignored with --capture" >&2
  fi

  tmpfile="$(mktemp)"
  trap 'rm --force "$tmpfile"' EXIT

  kitty "${kitty_args[@]}" sh -c "$* > \"$tmpfile\""

  if [[ -s "$tmpfile" ]]; then
    cat "$tmpfile"
  fi
elif [[ -n "$center" ]]; then
  kitty "${kitty_args[@]}" "$center_script" sh -c "$*"
else
  kitty "${kitty_args[@]}" sh -c "$*"
fi
