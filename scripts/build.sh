#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
APP_NAME="TouchBar Studio.app"
APP_BUNDLE="$DIST_DIR/$APP_NAME"
VERSION="${VERSION:-1.2.1}"
SIGN_IDENTITY="${SIGN_IDENTITY:-}"
MAKE_ZIP=false
UNIVERSAL=false

for arg in "$@"; do
  case "$arg" in
    --zip) MAKE_ZIP=true ;;
    --adhoc) SIGN_IDENTITY="-" ;;
    --universal) UNIVERSAL=true ;;
    *)
      echo "Usage: $0 [--zip] [--adhoc] [--universal]"
      exit 1
      ;;
  esac
done

echo "==> Building TouchBar Studio v${VERSION}..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"

cp "$ROOT_DIR/Resources/Info.plist" "$APP_BUNDLE/Contents/Info.plist"
cp "$ROOT_DIR/Resources/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
cp "$ROOT_DIR/LICENSE" "$APP_BUNDLE/Contents/Resources/LICENSE.txt"

SWIFT_FILES=()
while IFS= read -r file; do
  SWIFT_FILES+=("$file")
done < <(find "$ROOT_DIR/Sources/TouchBarStudio" -name '*.swift' | sort)

COMMON_FLAGS=(
  -O -parse-as-library
  -framework SwiftUI
  -framework AppKit
  -framework QuartzCore
  -framework UniformTypeIdentifiers
  -framework CoreAudio
  -framework AudioToolbox
  -framework ApplicationServices
  -framework UserNotifications
)

OUT_BIN="$APP_BUNDLE/Contents/MacOS/TouchBarStudio"

if [[ "$UNIVERSAL" == true ]]; then
  SDK_PATH="$(xcrun --show-sdk-path)"
  echo "==> Compiling ${#SWIFT_FILES[@]} Swift modules (Universal: arm64 + x86_64)..."
  TMP_ARM="$DIST_DIR/TouchBarStudio-arm64"
  TMP_X64="$DIST_DIR/TouchBarStudio-x86_64"
  rm -f "$TMP_ARM" "$TMP_X64"

  swiftc -sdk "$SDK_PATH" -target arm64-apple-macos14.0 "${COMMON_FLAGS[@]}" "${SWIFT_FILES[@]}" -o "$TMP_ARM"
  swiftc -sdk "$SDK_PATH" -target x86_64-apple-macos14.0 "${COMMON_FLAGS[@]}" "${SWIFT_FILES[@]}" -o "$TMP_X64"

  lipo -create -output "$OUT_BIN" "$TMP_ARM" "$TMP_X64"
  rm -f "$TMP_ARM" "$TMP_X64"
  lipo -info "$OUT_BIN"
else
  echo "==> Compiling ${#SWIFT_FILES[@]} Swift modules ($(uname -m))..."
  swiftc "${COMMON_FLAGS[@]}" "${SWIFT_FILES[@]}" -o "$OUT_BIN"
fi

chmod +x "$OUT_BIN"

# An "Apple Development" certificate carries the developer's email, so a ZIP meant for other
# people never picks it up by itself. Set SIGN_IDENTITY to sign a release with Developer ID.
if [[ -z "$SIGN_IDENTITY" && "$MAKE_ZIP" == true ]]; then
  SIGN_IDENTITY="-"
fi

if [[ -z "$SIGN_IDENTITY" ]]; then
  AUTO_ID="$(security find-identity -v -p codesigning 2>/dev/null | awk -F'"' '/Apple Development:/ {print $2; exit}' || true)"
  if [[ -n "$AUTO_ID" ]]; then
    SIGN_IDENTITY="$AUTO_ID"
  else
    SIGN_IDENTITY="-"
  fi
fi

echo "==> Signing app with identity: $SIGN_IDENTITY"
codesign --force --deep --sign "$SIGN_IDENTITY" "$APP_BUNDLE"

echo "==> Build complete: $APP_BUNDLE"

if [[ "$MAKE_ZIP" == true ]]; then
  if [[ "$UNIVERSAL" == true ]]; then
    ARCH_LABEL="universal"
  else
    ARCH_LABEL="$(uname -m)"
  fi
  ZIP_PATH="$DIST_DIR/TouchBar-Studio-v${VERSION}-macOS-${ARCH_LABEL}.zip"
  rm -f "$ZIP_PATH"
  echo "==> Packaging release ZIP: $ZIP_PATH"
  ditto -c -k --sequesterRsrc --keepParent "$APP_BUNDLE" "$ZIP_PATH"
  shasum -a 256 "$ZIP_PATH"
fi
