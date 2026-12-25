#!/usr/bin/env bash
set -euo pipefail

APP_NAME="MacPhotoView"
BUNDLE_ID="com.macphotoview.mac"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SRC_APP="$SCRIPT_DIR/${APP_NAME}.app"
DEST_APP="/Applications/${APP_NAME}.app"
SRC_SWIFT="$DEST_APP/Contents/Resources/Sources/MacPhotoView.swift"
DEST_EXEC="$DEST_APP/Contents/MacOS/${APP_NAME}"

# ── UNINSTALL MODE ────────────────────────────────────────────────────────────
if [[ "${1:-}" == "--uninstall" || "${1:-}" == "-u" || "${1:-}" == "uninstall" ]]; then
    echo "=========================================================="
    echo "   Uninstalling $APP_NAME (Zero-Trace Removal)"
    echo "=========================================================="
    echo "[1/3] Closing $APP_NAME if running..."
    osascript -e "tell application \"$APP_NAME\" to quit" >/dev/null 2>&1 || true
    pkill -x "$APP_NAME" >/dev/null 2>&1 || true
    pkill -f "${APP_NAME}.app/Contents/MacOS/${APP_NAME}" >/dev/null 2>&1 || true
    sleep 0.5
    pkill -9 -x "$APP_NAME" >/dev/null 2>&1 || true

    echo "[2/3] Unregistering and removing ${APP_NAME}.app..."
    LSREG="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
    if [[ -x "$LSREG" ]]; then
        "$LSREG" -u "$DEST_APP" >/dev/null 2>&1 || true
        "$LSREG" -u "$HOME/Applications/${APP_NAME}.app" >/dev/null 2>&1 || true
    fi
    rm -rf "$DEST_APP" "$HOME/Applications/${APP_NAME}.app"

    echo "[3/3] Removing caches, preferences, support files, saved state & logs..."
    rm -rf "$HOME/Library/Caches/$APP_NAME" \
           "$HOME/Library/Caches/$BUNDLE_ID" \
           "$HOME/Library/Application Support/$APP_NAME" \
           "$HOME/Library/Application Support/$BUNDLE_ID" \
           "$HOME/Library/Saved Application State/${BUNDLE_ID}.savedState" \
           "$HOME/Library/HTTPStorages/$BUNDLE_ID" \
           "$HOME/Library/WebKit/$BUNDLE_ID"
    rm -f  "$HOME/Library/Logs/${APP_NAME}.log" \
           "$HOME/Library/Preferences/${BUNDLE_ID}.plist"
    rm -f  "$HOME/Library/Application Support/CrashReporter/${APP_NAME}"*.plist 2>/dev/null || true
    defaults delete "$BUNDLE_ID" >/dev/null 2>&1 || true

    echo ""
    echo "✓ $APP_NAME has been completely uninstalled (zero leftovers)."
    echo "  None of your personal photos were modified."
    exit 0
fi

# ── INSTALL MODE ──────────────────────────────────────────────────────────────
echo "=========================================================="
echo "   $APP_NAME Native Swift Installer for macOS"
echo "   Universal (Apple Silicon + Intel) | macOS 14+ / Golden Gate"
echo "=========================================================="
echo ""

if [[ ! -d "$SRC_APP" ]]; then
    echo "Error: $SRC_APP not found next to MacPhotoView.command."
    exit 1
fi

echo "[1/5] Checking Apple native Swift compiler (xcrun swiftc)..."
if ! command -v xcrun >/dev/null 2>&1 || ! xcrun --find swiftc >/dev/null 2>&1; then
    echo "  Apple Command Line Tools not found. Launching installer..."
    xcode-select --install || true
    echo "  After installation finishes, run: bash MacPhotoView.command"
    exit 1
fi
SWIFT_VER="$(xcrun swiftc --version | head -n 1)"
echo "  ✓ $SWIFT_VER"

echo "[2/5] Installing ${APP_NAME}.app to /Applications..."
xattr -cr "$SCRIPT_DIR" 2>/dev/null || true
osascript -e "tell application \"$APP_NAME\" to quit" >/dev/null 2>&1 || true
sleep 1
rm -rf "$DEST_APP"
cp -R "$SRC_APP" "$DEST_APP"
xattr -cr "$DEST_APP" 2>/dev/null || true

echo "[3/5] Compiling pure native Swift + AppKit + CoreImage + ImageIO binary..."
rm -f "$DEST_EXEC"
COMMON_FLAGS=(
    -O
    -swift-version 5
    -framework AppKit
    -framework CoreImage
    -framework ImageIO
    -framework UniformTypeIdentifiers
)
HOST_ARCH="$(uname -m)"
TMP_BUILD="$(mktemp -d)"
trap 'rm -rf "$TMP_BUILD"' EXIT

BUILT_UNIVERSAL=0
if command -v lipo >/dev/null 2>&1; then
    if xcrun swiftc "${COMMON_FLAGS[@]}" -target arm64-apple-macos14.0 "$SRC_SWIFT" -o "$TMP_BUILD/MPV-arm64" 2>"$TMP_BUILD/arm64.log" \
       && xcrun swiftc "${COMMON_FLAGS[@]}" -target x86_64-apple-macos14.0 "$SRC_SWIFT" -o "$TMP_BUILD/MPV-x86_64" 2>"$TMP_BUILD/x86_64.log"; then
        lipo -create "$TMP_BUILD/MPV-arm64" "$TMP_BUILD/MPV-x86_64" -output "$DEST_EXEC"
        BUILT_UNIVERSAL=1
        echo "  ✓ Compiled Universal binary (arm64 + x86_64)"
    fi
fi

if [[ "$BUILT_UNIVERSAL" -eq 0 ]]; then
    echo "  Building native binary for host architecture (${HOST_ARCH})..."
    xcrun swiftc "${COMMON_FLAGS[@]}" -target "${HOST_ARCH}-apple-macos14.0" "$SRC_SWIFT" -o "$DEST_EXEC"
    echo "  ✓ Compiled native ${HOST_ARCH} binary"
fi
chmod +x "$DEST_EXEC"

echo "[4/5] Ad-hoc signing sealed app bundle & clearing quarantine..."
xattr -cr "$DEST_APP" 2>/dev/null || true
codesign --force --deep --sign - "$DEST_APP"
xattr -cr "$DEST_APP" 2>/dev/null || true

echo "[5/5] Launching $APP_NAME..."
open "$DEST_APP"

echo ""
echo "✓ Done! $APP_NAME 2.2.0 is installed in /Applications."
echo "  To uninstall completely later: bash MacPhotoView.command --uninstall"
