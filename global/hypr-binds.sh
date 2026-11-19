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
  0) echo "" ;;
  1) echo "$K_SHIFT" ;;
  4) echo "$K_CTRL" ;;
  5) echo "${K_CTRL}${K_SHIFT}" ;;
  8) echo "$K_ALT" ;;
  12) echo "${K_ALT}${K_CTRL}" ;;
  64) echo "$K_SUPER" ;;
  65) echo "${K_SUPER} ${K_SHIFT}" ;;
  68) echo "${K_SUPER} ${K_CTRL}" ;;
  69) echo "${K_SUPER} ${K_CTRL}${K_SHIFT}" ;;
  72) echo "${K_SUPER} ${K_ALT}" ;;
  73) echo "${K_SUPER} ${K_ALT}${K_SHIFT}" ;;
  77) echo "${K_SUPER} ${K_CTRL} ${K_ALT} ${K_SHIFT}" ;;
  *) echo "mod:$1" ;;
  esac
}

function get_key_label() {
  case "$1" in
  "left") echo "" ;;
  "down") echo "" ;;
  "up") echo "" ;;
  "right") echo "" ;;
  "space") echo "󱁐" ;;
  "return") echo "󰌑" ;;
  "comma") echo "," ;;
  "period") echo "." ;;
  "semicolon") echo ";" ;;
  "PRINT") echo "Prt" ;;
  "mouse_down") echo "󱕐" ;;
  "mouse_up") echo "󱕑" ;;
  "mouse:272") echo "󰍽 (L)" ;;
  "mouse:273") echo "󰍽 (R)" ;;
  "XF86AudioLowerVolume") echo "󰝞" ;;
  "XF86AudioMicMute") echo "󰍭" ;;
  "XF86AudioMute") echo "󰝟" ;;
  "XF86AudioNext") echo "󰒭" ;;
  "XF86AudioPause") echo "󰏤" ;;
  "XF86AudioPlay") echo "󰐊" ;;
  "XF86AudioPrev") echo "󰒮" ;;
  "XF86AudioRaiseVolume") echo "󰝝" ;;
  "XF86MonBrightnessDown") echo "󱩎" ;;
  "XF86MonBrightnessUp") echo "󱩕" ;;
  *) echo "${1,,}" ;; # lowercase, no tr subprocess
  esac
}

function display_binds() {
  # One jq call for the whole list instead of one jq per bind.
  hyprctl binds -j |
    jq --raw-output '.[] | [.modmask, .key, .description] | @tsv' |
    while IFS=$'\t' read -r modmask key desc; do
      local mod_label key_label
      mod_label=$(get_modmask_label "$modmask")
      key_label=$(get_key_label "$key")

      if [[ -n "$mod_label" ]]; then
        printf '[ %s %s ] %s\n' "$mod_label" "$key_label" "$desc"
      else
        printf '[ %s ] %s\n' "$key_label" "$desc"
      fi
    done
}

display_binds | fsel --dmenu >/dev/null || true
