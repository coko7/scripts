#!/usr/bin/env bash
# Usage: center-term-output.sh <command> [args...]

if (($# == 0)); then
  echo "Usage: ${0##*/} <command> [args...]" >&2
  exit 1
fi

strip_ansi() {
  sed --regexp-extended 's/\x1b\[[0-9;?]*[A-Za-z]//g'
}

center_line() {
  local text="$1" cols visible pad

  cols=$(tput cols)
  visible=$(strip_ansi <<<"$text" | wc --max-line-length)
  pad=$(((cols - visible) / 2))

  ((pad < 0)) && pad=0
  printf '%*s%s\n' "$pad" '' "$text"
}

tput civis
trap 'tput cnorm' EXIT

sleep 0.1 # let Hyprland finish sizing the floating window
clear

output=$(CLICOLOR_FORCE=1 "$@" 2>&1)
status=$?

cols=$(tput cols)
rows=$(tput lines)
width=$(strip_ansi <<<"$output" | wc --max-line-length)
height=$(wc --lines <<<"$output")

pad_left=$(((cols - width) / 2))
pad_top=$(((rows - height - 3) / 2))
((pad_left < 0)) && pad_left=0
((pad_top < 0)) && pad_top=0
padding=$(printf '%*s' "$pad_left" '')

for ((i = 0; i < pad_top; i++)); do echo; done
while IFS= read -r line; do
  printf '%s%s\n' "$padding" "$line"
done <<<"$output"

echo
if ((status != 0)); then
  center_line "Command exited with status $status"
fi

center_line "Press any key to close…"
read -r -s -n 1
