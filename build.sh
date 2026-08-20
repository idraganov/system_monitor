#!/bin/bash
APP_NAME="System_Monitor"
APP_DIR="${APP_NAME}.app"
CONTENTS_DIR="${APP_DIR}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"

echo "Building $APP_NAME..."

# Create necessary directories
mkdir -p "$MACOS_DIR"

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
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>LSUIElement</key>
    <true/>
</dict>
</plist>
EOF

# Compile the Swift code into the app bundle
echo "Compiling Swift code..."
swiftc -parse-as-library -o "$MACOS_DIR/SystemMonitor" main.swift smc_reader.swift -framework IOKit

if [ $? -eq 0 ]; then
    echo "✅ Build complete! You can now run '$APP_DIR'"
else
    echo "❌ Build failed."
    exit 1
fi
