#!/usr/bin/env bash
#
# appimg-install.sh — integrate an AppImage into your desktop
#
# Usage:   appimg-install.sh /path/to/MyApp.AppImage [CustomName]
#
# What it does:
#   1. Checks the file and extracts it (nothing is moved if this fails)
#   2. Moves the AppImage to ~/.local/bin (renamed to lowercase, no spaces)
#   3. Installs its icon and reads the embedded .desktop file (if any)
#   4. Creates a desktop entry in ~/.local/share/applications
#   5. Refreshes the desktop database so it shows up in your launcher

set -o errexit -o nounset -o pipefail

# ---------- helpers ----------
err() {
  printf '\033[1;31merror:\033[0m %s\n' "$*" >&2
  exit 1
}
info() { printf '\033[1;32m==>\033[0m %s\n' "$*"; }

# ---------- args ----------
[[ $# -ge 1 ]] || err "usage: $(basename "$0") /path/to/App.AppImage [CustomName]"

APPIMAGE_SRC="$1"
CUSTOM_NAME="${2:-}"

[[ -f "$APPIMAGE_SRC" ]] || err "file not found: $APPIMAGE_SRC"

# ---------- paths ----------
BIN_DIR="$HOME/.local/bin"
ICON_DIR="$HOME/.local/share/icons"
DESKTOP_DIR="$HOME/.local/share/applications"

mkdir --parents "$BIN_DIR" "$ICON_DIR" "$DESKTOP_DIR"

# Derive a clean, launcher-friendly base name: "My App-1.2.3-x86_64.AppImage" -> "my-app"
BASENAME="$(basename "$APPIMAGE_SRC")"
# The architecture goes first: stripping versions first would turn "x86_64" into "x".
CLEAN_NAME="$(echo "${BASENAME%.[Aa]pp[Ii]mage}" |
  sed --regexp-extended 's/(x86_64|amd64|aarch64|arm64|armhf|i[36]86)//gI' |
  sed --regexp-extended 's/[-_. ]v?[0-9]+(\.[0-9]+)*//g' |
  sed --regexp-extended 's/[^A-Za-z0-9]+/-/g; s/^-+|-+$//g' |
  tr '[:upper:]' '[:lower:]')"
[[ -n "$CLEAN_NAME" ]] || CLEAN_NAME="$(echo "${BASENAME%.*}" | tr '[:upper:]' '[:lower:]')"

TARGET="$BIN_DIR/$CLEAN_NAME.AppImage"

# ---------- 1. validate ----------
APPIMAGE_SRC="$(realpath "$APPIMAGE_SRC")"

# read_hex <offset> <length>: print bytes of the AppImage as hex
read_hex() {
  od --address-radix=n --format=x1 --skip-bytes="$1" --read-bytes="$2" "$APPIMAGE_SRC" | tr --delete ' \n'
}

[[ "$(read_hex 0 4)" == "7f454c46" ]] ||
  err "not an ELF binary (bad download?): $(file --brief "$APPIMAGE_SRC" 2>/dev/null || true)"

case "$(read_hex 18 2)" in
3e00) APP_ARCH="x86_64" ;;
b700) APP_ARCH="aarch64" ;;
0300) APP_ARCH="i386" ;;
2800) APP_ARCH="arm" ;;
*) APP_ARCH="unknown" ;;
esac
HOST_ARCH="$(uname --machine)"
case "$APP_ARCH:$HOST_ARCH" in
"$HOST_ARCH:$HOST_ARCH" | unknown:* | i386:x86_64 | i386:i?86 | arm:arm* | arm:aarch64) ;;
*) err "this AppImage is built for $APP_ARCH, but this machine is $HOST_ARCH" ;;
esac

# ---------- 2. extract, then install ----------
TMPDIR_EXTRACT="$(mktemp --directory)"
cleanup() { rm --recursive --force "$TMPDIR_EXTRACT"; }
trap cleanup EXIT

SQUASH="$TMPDIR_EXTRACT/squashfs-root"
EXTRACT_LOG="$TMPDIR_EXTRACT/extract.log"

info "Extracting AppImage contents (icon + metadata)..."
if [[ "$(read_hex 8 3)" == "414901" ]]; then
  # Type 1 AppImages are ISO 9660 images and have no --appimage-extract
  command -v bsdtar >/dev/null 2>&1 || err "type 1 AppImage: bsdtar (libarchive) is required"
  mkdir "$SQUASH"
  EXTRACT_CMD=(bsdtar --extract --file "$APPIMAGE_SRC" --directory "$SQUASH")
else
  chmod +x "$APPIMAGE_SRC"
  EXTRACT_CMD=("$APPIMAGE_SRC" --appimage-extract)
fi

if ! (cd "$TMPDIR_EXTRACT" && "${EXTRACT_CMD[@]}") >"$EXTRACT_LOG" 2>&1; then
  tail --lines=20 "$EXTRACT_LOG" >&2
  err "extraction failed (output above); the AppImage was not moved"
fi
[[ -d "$SQUASH" ]] || err "extraction produced no squashfs-root directory"

info "Installing AppImage to $TARGET"
if [[ "$APPIMAGE_SRC" != "$(realpath --canonicalize-missing "$TARGET")" ]]; then
  mv --interactive "$APPIMAGE_SRC" "$TARGET"
fi
chmod +x "$TARGET"

# --- find the icon ---
# Priority: .DirIcon (resolving symlinks) -> top-level png/svg -> biggest icon in usr/share/icons
ICON_SRC=""
if [[ -e "$SQUASH/.DirIcon" ]]; then
  ICON_SRC="$(realpath "$SQUASH/.DirIcon" 2>/dev/null || true)"
fi
if [[ -z "$ICON_SRC" || ! -s "$ICON_SRC" ]]; then
  ICON_SRC="$(find -L "$SQUASH" -maxdepth 1 -type f \( -name '*.png' -o -name '*.svg' \) | head --lines=1 || true)"
fi
if [[ -z "$ICON_SRC" ]]; then
  # pick the largest png in the icon theme dirs (usually the highest resolution)
  ICON_SRC="$(find "$SQUASH/usr/share/icons" -type f -name '*.png' -printf '%s %p\n' 2>/dev/null |
    sort --reverse --numeric-sort | head --lines=1 | cut --delimiter=' ' --fields=2- || true)"
fi
if [[ -z "$ICON_SRC" ]]; then
  ICON_SRC="$(find "$SQUASH" -type f -name '*.svg' 2>/dev/null | head --lines=1 || true)"
fi

ICON_PATH=""
if [[ -n "$ICON_SRC" && -s "$ICON_SRC" ]]; then
  # .DirIcon has no extension, so go by content
  case "$(file --brief --mime-type "$ICON_SRC")" in
  image/svg*) EXT="svg" ;;
  image/x-xpm*) EXT="xpm" ;;
  *) EXT="png" ;;
  esac
  ICON_PATH="$ICON_DIR/$CLEAN_NAME.$EXT"
  cp "$ICON_SRC" "$ICON_PATH"
  info "Icon installed: $ICON_PATH"
else
  info "No icon found inside the AppImage — the entry will use a generic icon."
fi

# --- read the embedded .desktop file for metadata ---
EMBEDDED_DESKTOP="$(find -L "$SQUASH" -maxdepth 1 -name '*.desktop' -type f | head --lines=1 || true)"

get_key() { # get_key <key> <file>
  grep --max-count=1 "^$1=" "$2" 2>/dev/null | cut --delimiter== --fields=2- || true
}

APP_NAME=""
CATEGORIES=""
COMMENT=""
MIMETYPE=""
TERMINAL="false"
if [[ -n "$EMBEDDED_DESKTOP" ]]; then
  APP_NAME="$(get_key Name "$EMBEDDED_DESKTOP")"
  CATEGORIES="$(get_key Categories "$EMBEDDED_DESKTOP")"
  COMMENT="$(get_key Comment "$EMBEDDED_DESKTOP")"
  MIMETYPE="$(get_key MimeType "$EMBEDDED_DESKTOP")"
  TERMINAL="$(get_key Terminal "$EMBEDDED_DESKTOP")"
fi

# overrides / fallbacks
[[ -n "$CUSTOM_NAME" ]] && APP_NAME="$CUSTOM_NAME"
[[ -n "$APP_NAME" ]] || APP_NAME="$CLEAN_NAME"
[[ -n "$CATEGORIES" ]] || CATEGORIES="Utility;"
[[ "$CATEGORIES" == *\; ]] || CATEGORIES="$CATEGORIES;"
[[ "$TERMINAL" == "true" ]] || TERMINAL="false"

# ---------- 3. write the desktop entry ----------
DESKTOP_FILE="$DESKTOP_DIR/$CLEAN_NAME.desktop"
info "Creating desktop entry: $DESKTOP_FILE"

{
  echo "[Desktop Entry]"
  echo "Type=Application"
  echo "Name=$APP_NAME"
  [[ -n "$COMMENT" ]] && echo "Comment=$COMMENT"
  echo "Exec=\"$TARGET\" %U"
  [[ -n "$ICON_PATH" ]] && echo "Icon=$ICON_PATH"
  echo "Terminal=$TERMINAL"
  echo "Categories=$CATEGORIES"
  [[ -n "$MIMETYPE" ]] && echo "MimeType=$MIMETYPE"
  echo "X-AppImage-Path=$TARGET"
} >"$DESKTOP_FILE"

chmod 644 "$DESKTOP_FILE"

# ---------- 4. refresh caches ----------
if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database "$DESKTOP_DIR" 2>/dev/null || true
fi
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
  gtk-update-icon-cache --quiet "$ICON_DIR" 2>/dev/null || true
fi

info "Done! '$APP_NAME' should now appear in your application launcher."
echo
echo "  Binary : $TARGET"
echo "  Desktop: $DESKTOP_FILE"
[[ -n "$ICON_PATH" ]] && echo "  Icon   : $ICON_PATH"
echo
echo "To uninstall:  rm '$TARGET' '$DESKTOP_FILE'${ICON_PATH:+ '$ICON_PATH'}"
