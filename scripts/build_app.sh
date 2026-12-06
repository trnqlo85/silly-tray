#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$ROOT_DIR/Resources/Info.plist")"
CONFIG="release"
MAKE_DMG="false"
UNIVERSAL="true"

for arg in "$@"; do
  case "$arg" in
    --debug)
      CONFIG="debug"
      ;;
    --dmg)
      MAKE_DMG="true"
      ;;
    --host-only)
      UNIVERSAL="false"
      ;;
    *)
      echo "Unknown option: $arg" >&2
      exit 1
      ;;
  esac
done

APP_NAME="Silly Tray.app"
APP_DIR="$ROOT_DIR/build/$APP_NAME"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

rm -rf "$ROOT_DIR/build/DesktopnDownloadBar.app" "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

if [[ "$UNIVERSAL" == "true" ]]; then
  echo "Building Silly Tray ($CONFIG, universal: arm64 + x86_64)..."
  swift build -c "$CONFIG" --triple arm64-apple-macosx
  swift build -c "$CONFIG" --triple x86_64-apple-macosx
  ARM_BIN="$(swift build -c "$CONFIG" --triple arm64-apple-macosx --show-bin-path)/SillyTray"
  X86_BIN="$(swift build -c "$CONFIG" --triple x86_64-apple-macosx --show-bin-path)/SillyTray"
  lipo -create "$ARM_BIN" "$X86_BIN" -output "$MACOS_DIR/SillyTray"
else
  echo "Building Silly Tray ($CONFIG, host architecture)..."
  swift build -c "$CONFIG"
  BIN_PATH="$(swift build -c "$CONFIG" --show-bin-path)/SillyTray"
  cp "$BIN_PATH" "$MACOS_DIR/SillyTray"
fi

chmod +x "$MACOS_DIR/SillyTray"
lipo -info "$MACOS_DIR/SillyTray"
cp "$ROOT_DIR/Resources/Info.plist" "$CONTENTS_DIR/Info.plist"
cp "$ROOT_DIR/Resources/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"

echo "Signing ad-hoc..."
codesign --force --deep --sign - "$APP_DIR"
codesign --verify --verbose "$APP_DIR"

echo "Built bundle at: $APP_DIR"

if [[ "$MAKE_DMG" == "true" ]]; then
  DIST_DIR="$ROOT_DIR/dist"
  DMG_NAME="SillyTray-${VERSION}.dmg"
  DMG_PATH="$DIST_DIR/$DMG_NAME"
  STAGE_DIR="$(mktemp -d)"
  trap 'rm -rf "$STAGE_DIR"' EXIT

  mkdir -p "$DIST_DIR"
  cp -R "$APP_DIR" "$STAGE_DIR/"
  ln -s /Applications "$STAGE_DIR/Applications"

  rm -f "$DMG_PATH" "${DMG_PATH}.sha256"
  echo "Creating DMG at $DMG_PATH..."
  hdiutil create \
    -volname "Silly Tray" \
    -srcfolder "$STAGE_DIR" \
    -ov \
    -format UDZO \
    "$DMG_PATH"

  (cd "$DIST_DIR" && shasum -a 256 "$DMG_NAME" > "${DMG_NAME}.sha256")
  echo "Created DMG and checksum:"
  cat "${DMG_PATH}.sha256"
fi
