#!/usr/bin/env bash
#
# Searchable Hyprland keybind cheatsheet using fsel (TUI) instead of rofi.
#

set -euo pipefail

function get_modmask_label() {
  local K_SUPER=""
  local K_CTRL="󰘴"
  local K_ALT="󰘵"
  local K_SHIFT="󰘶"

  case "$1" in
  0) REPLY="" ;;
  1) REPLY="$K_SHIFT" ;;
  4) REPLY="$K_CTRL" ;;
  5) REPLY="${K_CTRL}${K_SHIFT}" ;;
  8) REPLY="$K_ALT" ;;
  12) REPLY="${K_ALT}${K_CTRL}" ;;
  64) REPLY="$K_SUPER" ;;
  65) REPLY="${K_SUPER} ${K_SHIFT}" ;;
  68) REPLY="${K_SUPER} ${K_CTRL}" ;;
  69) REPLY="${K_SUPER} ${K_CTRL}${K_SHIFT}" ;;
  72) REPLY="${K_SUPER} ${K_ALT}" ;;
  73) REPLY="${K_SUPER} ${K_ALT}${K_SHIFT}" ;;
  77) REPLY="${K_SUPER} ${K_CTRL} ${K_ALT} ${K_SHIFT}" ;;
  *) REPLY="mod:$1" ;; # don't kill the whole list over one odd bind
  esac
}

# Plain-text words for the modifiers, used only for matching (never shown).
# Hyprland modmask is a bitfield: SHIFT=1, CTRL=4, ALT=8, SUPER=64.
function get_modmask_words() {
  local modmask="$1"
  local words=()
  ((modmask & 64)) && words+=("super" "win" "mod")
  ((modmask & 4)) && words+=("control" "ctrl")
  ((modmask & 8)) && words+=("alt")
  ((modmask & 1)) && words+=("shift")
  REPLY="${words[*]}"
}

# Plain-text words for the key, so "return" or "left" match their icons.
function get_key_words() {
  case "$1" in
  "return") REPLY="return enter" ;;
  "mouse:272") REPLY="mouse left click" ;;
  "mouse:273") REPLY="mouse right click" ;;
  "mouse_down" | "mouse_up") REPLY="mouse scroll wheel ${1#mouse_}" ;;
  "PRINT") REPLY="print screenshot" ;;
  *) REPLY="${1,,}" ;;
  esac
}

function get_key_label() {
  case "$1" in
  "left") REPLY="" ;;
  "down") REPLY="" ;;
  "up") REPLY="" ;;
  "right") REPLY="" ;;
  "space") REPLY="󱁐" ;;
  "return") REPLY="󰌑" ;;
  "comma") REPLY="," ;;
  "period") REPLY="." ;;
  "semicolon") REPLY=";" ;;
  "PRINT") REPLY="Prt" ;;
  "mouse_down") REPLY="󱕐" ;;
  "mouse_up") REPLY="󱕑" ;;
  "mouse:272") REPLY="󰍽 (L)" ;;
  "mouse:273") REPLY="󰍽 (R)" ;;
  "XF86AudioLowerVolume") REPLY="󰝞" ;;
  "XF86AudioMicMute") REPLY="󰍭" ;;
  "XF86AudioMute") REPLY="󰝟" ;;
  "XF86AudioNext") REPLY="󰒭" ;;
  "XF86AudioPause") REPLY="󰏤" ;;
  "XF86AudioPlay") REPLY="󰐊" ;;
  "XF86AudioPrev") REPLY="󰒮" ;;
  "XF86AudioRaiseVolume") REPLY="󰝝" ;;
  "XF86MonBrightnessDown") REPLY="󱩎" ;;
  "XF86MonBrightnessUp") REPLY="󱩕" ;;
  *) REPLY="${1,,}" ;; # lowercase, no tr subprocess
  esac
}

function display_binds() {
  # One jq call for the whole list instead of one jq per bind.
  hyprctl binds -j |
    jq --raw-output '.[] | [.modmask, .key, .description] | @tsv' |
    while IFS=$'\t' read -r modmask key desc; do
      # The get_* helpers return through $REPLY instead of echo, so no
      # $(...) subshell is forked per call.
      local mod_label key_label display search
      get_modmask_label "$modmask" && mod_label="$REPLY"
      get_key_label "$key" && key_label="$REPLY"
      if [[ -n "$mod_label" ]]; then
        display="[ $mod_label $key_label ] $desc"
      else
        display="[ $key_label ] $desc"
      fi
      get_modmask_words "$modmask" && search="$REPLY"
      get_key_words "$key" && search+=" $REPLY"
      # Column 1 is shown, column 2 is only searched (see run_picker).
      printf '%s\t%s\n' "$display" "$search"
    done
}

display_binds |
  fsel --dmenu \
    --delimiter $'\t' \
    --with-nth 1 \
    --match-nth 1,2 \
    >/dev/null || true
