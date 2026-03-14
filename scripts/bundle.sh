#!/bin/bash
set -euo pipefail

APP_NAME="Whispr"
BUNDLE_ID="com.whispr.app"
VERSION="${1:-1.0.0}"
BUILD_DIR=".build/release"
APP_BUNDLE="dist/${APP_NAME}.app"
DMG_NAME="dist/${APP_NAME}-${VERSION}.dmg"

echo "==> Building release binary..."
swift build -c release --disable-sandbox

echo "==> Creating app bundle..."
rm -rf dist
mkdir -p "${APP_BUNDLE}/Contents/MacOS"
mkdir -p "${APP_BUNDLE}/Contents/Resources"

# Copy binary
cp "${BUILD_DIR}/${APP_NAME}" "${APP_BUNDLE}/Contents/MacOS/${APP_NAME}"

# Copy icon
cp "Whispr/Resources/AppIcon.icns" "${APP_BUNDLE}/Contents/Resources/AppIcon.icns"

# Copy all SPM resource bundles into Contents/Resources/
ARCH_BUILD_DIR=".build/arm64-apple-macosx/release"
for BUNDLE in "${ARCH_BUILD_DIR}"/*.bundle; do
    if [ -d "${BUNDLE}" ]; then
        cp -R "${BUNDLE}" "${APP_BUNDLE}/Contents/Resources/"
        echo "  Copied resource bundle: $(basename "${BUNDLE}")"
    fi
done

# Compile MLX Metal shaders into metallib (SPM cannot compile .metal files)
echo "==> Compiling Metal shaders..."
MLX_ROOT=".build/checkouts/mlx-swift/Source/Cmlx"
if [ -d "${MLX_ROOT}" ]; then
    KERNEL_DIR="${MLX_ROOT}/mlx/mlx/backend/metal/kernels"
    GENERATED_DIR="${MLX_ROOT}/mlx-generated/metal"
    INCLUDE_ROOT="${MLX_ROOT}/mlx"
    TMPDIR_AIR=$(mktemp -d)
    METAL_COUNT=0
    for f in $(find "${GENERATED_DIR}" -name "*.metal" 2>/dev/null); do
        NAME=$(basename "$f" .metal)
        xcrun -sdk macosx metal -c \
            -I "${INCLUDE_ROOT}" -I "${KERNEL_DIR}" -I "${GENERATED_DIR}" \
            "$f" -o "${TMPDIR_AIR}/${NAME}.air" 2>/dev/null && ((METAL_COUNT++))
    done
    if [ "$METAL_COUNT" -gt 0 ]; then
        find "${TMPDIR_AIR}" -name "*.air" | xargs \
            xcrun -sdk macosx metallib -o "${APP_BUNDLE}/Contents/MacOS/mlx.metallib"
        echo "  Compiled ${METAL_COUNT} shaders into mlx.metallib"
    fi
    rm -rf "${TMPDIR_AIR}"
fi

# Generate Info.plist with full metadata
cat > "${APP_BUNDLE}/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>${APP_NAME}</string>
    <key>CFBundleDisplayName</key>
    <string>${APP_NAME}</string>
    <key>CFBundleIdentifier</key>
    <string>${BUNDLE_ID}</string>
    <key>CFBundleVersion</key>
    <string>${VERSION}</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleExecutable</key>
    <string>${APP_NAME}</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSMicrophoneUsageDescription</key>
    <string>Whispr 需要使用麦克风来采集您的语音并转录为文字。</string>
    <key>NSAccessibilityUsageDescription</key>
    <string>Whispr 需要辅助功能权限来将转录的文字输入到其他应用。</string>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
PLIST

# Sign with entitlements (ad-hoc for local use)
echo "==> Signing app bundle..."
codesign --force --deep --sign - \
    --entitlements "Whispr/Resources/Whispr.entitlements" \
    "${APP_BUNDLE}"

echo "==> Creating DMG..."
rm -f "${DMG_NAME}"
hdiutil create -volname "${APP_NAME}" \
    -srcfolder "dist/${APP_NAME}.app" \
    -ov -format UDZO \
    "${DMG_NAME}"

echo ""
echo "Done!"
echo "  App:  ${APP_BUNDLE}"
echo "  DMG:  ${DMG_NAME}"
echo ""
echo "To install: open the DMG and drag Whispr to /Applications"
