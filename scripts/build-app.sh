#!/usr/bin/env bash
# DataPrep Studio — packaging validation (TASK-P4-007).
#
# Builds a release binary and packages it as a self-contained .app bundle:
# Info.plist (macOS 13 minimum, .dataprep document type), ad-hoc code signature
# (distribution decision C-2: local development, no Developer ID / notarization),
# then verifies structure, signature and a headless end-to-end self-check.
#
# Usage: bash scripts/build-app.sh [--keep]
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

APP_NAME="DataPrep Studio"
EXECUTABLE="DataPrepStudio"
DIST="$ROOT/dist"
APP="$DIST/$APP_NAME.app"
VERSION="0.4.0"
BUILD="4"

SWIFT_FLAGS=()
if ! sandbox-exec -p '(version 1)(allow default)' true >/dev/null 2>&1; then
  echo "build-app: sandbox-exec unavailable — using --disable-sandbox"
  SWIFT_FLAGS+=(--disable-sandbox)
fi

echo "build-app: release build"
swift build -c release ${SWIFT_FLAGS[@]+"${SWIFT_FLAGS[@]}"}
BIN_DIR="$(swift build -c release ${SWIFT_FLAGS[@]+"${SWIFT_FLAGS[@]}"} --show-bin-path)"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cp "$BIN_DIR/DataPrepApp" "$APP/Contents/MacOS/$EXECUTABLE"
chmod +x "$APP/Contents/MacOS/$EXECUTABLE"

# SwiftPM resource bundles (P5 guided challenges: bundled dirty.csv). They live
# inside Contents/Resources so the code signature seals them; Challenges uses
# an explicit lookup rather than the generated `Bundle.module` accessor.
shopt -s nullglob
for resource_bundle in "$BIN_DIR"/*.bundle; do
  cp -R "$resource_bundle" "$APP/Contents/Resources/"
done
shopt -u nullglob

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleDisplayName</key><string>DataPrep Studio</string>
    <key>CFBundleExecutable</key><string>$EXECUTABLE</string>
    <key>CFBundleIdentifier</key><string>studio.dataprep.app</string>
    <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
    <key>CFBundleName</key><string>DataPrep Studio</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>$BUILD</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.productivity</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSPrincipalClass</key><string>NSApplication</string>
    <key>NSSupportsAutomaticGraphicsSwitching</key><true/>
    <key>CFBundleDocumentTypes</key>
    <array>
        <dict>
            <key>CFBundleTypeName</key><string>DataPrep Studio Project</string>
            <key>CFBundleTypeRole</key><string>Editor</string>
            <key>LSHandlerRank</key><string>Owner</string>
            <key>LSItemContentTypes</key><array><string>studio.dataprep.project</string></array>
            <key>CFBundleTypeExtensions</key><array><string>dataprep</string></array>
        </dict>
    </array>
    <key>UTExportedTypeDeclarations</key>
    <array>
        <dict>
            <key>UTTypeIdentifier</key><string>studio.dataprep.project</string>
            <key>UTTypeDescription</key><string>DataPrep Studio Project</string>
            <key>UTTypeConformsTo</key><array><string>com.apple.package</string></array>
            <key>UTTypeTagSpecification</key>
            <dict><key>public.filename-extension</key><array><string>dataprep</string></array></dict>
        </dict>
    </array>
</dict>
</plist>
PLIST

echo "build-app: ad-hoc signing (C-2, no Developer ID/notarization)"
codesign --force --sign - --timestamp=none "$APP" >/dev/null

echo "build-app: verify structure + signature"
plutil -lint "$APP/Contents/Info.plist" >/dev/null
codesign --verify --deep --strict --verbose=2 "$APP" 2>&1 | sed 's/^/  /'
test -x "$APP/Contents/MacOS/$EXECUTABLE"
file "$APP/Contents/MacOS/$EXECUTABLE" | sed 's/^/  /'

echo "build-app: minimum deployment target"
MINOS="$(otool -l "$APP/Contents/MacOS/$EXECUTABLE" | awk '/LC_BUILD_VERSION/{f=1} f&&/minos/{print $2; exit}')"
test "$MINOS" = "13.0" || { echo "build-app: unexpected minos '$MINOS'"; exit 1; }
echo "  minos=$MINOS"

echo "build-app: headless self-check from the bundle"
"$APP/Contents/MacOS/$EXECUTABLE" --self-check | sed 's/^/  /'

echo "build-app: GUI launch smoke (real NSWindow from the signed bundle)"
SMOKE_OUT="$(mktemp -d /tmp/dataprep-launch-smoke.XXXXXX)"
"$APP/Contents/MacOS/$EXECUTABLE" --a11y-audit --output "$SMOKE_OUT" 2>&1 | tail -2 | sed 's/^/  /'
test -f "$SMOKE_OUT/a11y-native-report.md"
grep -q "Verdict: \*\*PASS\*\*" "$SMOKE_OUT/a11y-native-report.md"
rm -rf "$SMOKE_OUT"

echo "build-app: PASS — $APP"
du -sh "$APP" | sed 's/^/  /'
