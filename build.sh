#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="System_Monitor"
FINAL_APP="${APP_NAME}.app"

# Build in a temporary folder. The existing app is replaced only when everything worked.
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT
APP_DIR="$WORK_DIR/${APP_NAME}.app"
CONTENTS_DIR="${APP_DIR}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"
MIN_MACOS="13.0"   # SMAppService (Launch at Login) needs macOS 13

echo "Building $APP_NAME..."

# Create necessary directories
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

# Generate all standard macOS icon sizes from the selected Pulse artwork.
ICONSET_DIR="$WORK_DIR/AppIcon.iconset"
mkdir -p "$ICONSET_DIR"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" assets/AppIcon.png --out "$ICONSET_DIR/icon_${size}x${size}.png" >/dev/null
    retina_size=$((size * 2))
    sips -z "$retina_size" "$retina_size" assets/AppIcon.png --out "$ICONSET_DIR/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET_DIR" -o "$RESOURCES_DIR/AppIcon.icns"

# Write Info.plist
cat <<EOF > "$CONTENTS_DIR/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>SystemMonitor</string>
    <key>CFBundleIdentifier</key>
    <string>com.draganov.systemmonitor</string>
    <key>CFBundleName</key>
    <string>System Monitor</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.2</string>
    <key>CFBundleVersion</key>
    <string>3</string>
    <key>LSMinimumSystemVersion</key>
    <string>${MIN_MACOS}</string>
    <key>LSUIElement</key>
    <true/>
</dict>
</plist>
EOF

# Compile the Swift code into the app bundle
echo "Compiling Swift code..."
if ! swiftc -O -parse-as-library \
        -target "$(uname -m)-apple-macos${MIN_MACOS}" \
        -o "$MACOS_DIR/SystemMonitor" \
        *.swift -framework IOKit; then
    echo "❌ Build failed."
    exit 1
fi

# Ad-hoc sign the whole bundle. The signature changes with every build, so macOS can ask for permissions again.
codesign --force --sign - "$APP_DIR"
codesign --verify --strict "$APP_DIR"

rm -rf "$FINAL_APP"
mv "$APP_DIR" "$FINAL_APP"

echo "✅ Build complete! You can now run '$FINAL_APP'"
