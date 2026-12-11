#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
APP_NAME="TouchBar Studio.app"
APP_BUNDLE="$DIST_DIR/$APP_NAME"
VERSION="${VERSION:-1.0.0}"
SIGN_IDENTITY="${SIGN_IDENTITY:-}"
MAKE_ZIP=false

for arg in "$@"; do
  case "$arg" in
    --zip) MAKE_ZIP=true ;;
    --adhoc) SIGN_IDENTITY="-" ;;
    *)
      echo "Uso: $0 [--zip] [--adhoc]"
      exit 1
      ;;
  esac
done

echo "==> Compilando TouchBar Studio v${VERSION}..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"

cp "$ROOT_DIR/Resources/Info.plist" "$APP_BUNDLE/Contents/Info.plist"
cp "$ROOT_DIR/Resources/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"

SWIFT_FILES=()
while IFS= read -r file; do
  SWIFT_FILES+=("$file")
done < <(find "$ROOT_DIR/Sources/TouchBarStudio" -name '*.swift' | sort)

echo "==> Compilando ${#SWIFT_FILES[@]} módulos Swift..."

swiftc -O -parse-as-library \
  -framework SwiftUI \
  -framework AppKit \
  -framework QuartzCore \
  -framework UniformTypeIdentifiers \
  -framework CoreAudio \
  -framework AudioToolbox \
  -framework ApplicationServices \
  "${SWIFT_FILES[@]}" \
  -o "$APP_BUNDLE/Contents/MacOS/TouchBarStudio"

chmod +x "$APP_BUNDLE/Contents/MacOS/TouchBarStudio"

if [[ -z "$SIGN_IDENTITY" ]]; then
  AUTO_ID="$(security find-identity -v -p codesigning 2>/dev/null | awk -F'"' '/Apple Development:/ {print $2; exit}' || true)"
  if [[ -n "$AUTO_ID" ]]; then
    SIGN_IDENTITY="$AUTO_ID"
  else
    SIGN_IDENTITY="-"
  fi
fi

echo "==> Firmando app con identidad: $SIGN_IDENTITY"
codesign --force --deep --sign "$SIGN_IDENTITY" "$APP_BUNDLE"

echo "==> Build completado: $APP_BUNDLE"

if [[ "$MAKE_ZIP" == true ]]; then
  ARCH="$(uname -m)"
  ZIP_PATH="$DIST_DIR/TouchBar-Studio-v${VERSION}-macOS-${ARCH}.zip"
  rm -f "$ZIP_PATH"
  echo "==> Empaquetando release ZIP: $ZIP_PATH"
  ditto -c -k --sequesterRsrc --keepParent "$APP_BUNDLE" "$ZIP_PATH"
  shasum -a 256 "$ZIP_PATH"
fi
