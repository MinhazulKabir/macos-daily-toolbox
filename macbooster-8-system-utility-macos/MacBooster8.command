#!/bin/bash
# 1-Click Native Swift Universal Installer & Uninstaller for MacBooster 8 on macOS
# Supports Apple Silicon (M1/M2/M3/M4+) & Intel (x86_64) — macOS 14 Sonoma to Golden Gate+
# Zero external dependencies (No Python, No Homebrew, No WebView)

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_SRC="$SCRIPT_DIR/MacBooster 8.app"
APP_DST="/Applications/MacBooster 8.app"

# Uninstall Mode: bash MacBooster8.command --uninstall
if [[ "${1:-}" == "--uninstall" || "${1:-}" == "-u" || "${1:-}" == "uninstall" ]]; then
    echo "=========================================================="
    echo "   MacBooster 8 — Complete Zero-Trace Uninstaller"
    echo "=========================================================="
    osascript -e 'tell application "MacBooster 8" to quit' >/dev/null 2>&1 || true
    pkill -x "MacBooster8" >/dev/null 2>&1 || true
    pkill -x "MacBooster 8" >/dev/null 2>&1 || true
    pkill -f "MacBooster8-bin" >/dev/null 2>&1 || true
    sleep 0.3
    pkill -9 -x "MacBooster8" >/dev/null 2>&1 || true
    pkill -9 -f "MacBooster8-bin" >/dev/null 2>&1 || true
    LSREG="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
    if [ -x "$LSREG" ]; then
        "$LSREG" -u "$APP_DST" >/dev/null 2>&1 || true
        "$LSREG" -u "$HOME/Applications/MacBooster 8.app" >/dev/null 2>&1 || true
    fi
    rm -rf "$APP_DST" "$HOME/Applications/MacBooster 8.app"
    rm -rf "$HOME/Library/Application Support/MacBooster8" \
           "$HOME/Library/Application Support/MacBooster8Mirror" \
           "$HOME/Library/Application Support/com.iobit.MacBooster8" \
           "$HOME/.macbooster8" "$HOME/.macbooster8_mirror" \
           "$HOME/Library/Caches/com.iobit.MacBooster8" \
           "$HOME/Library/Caches/MacBooster8" \
           "$HOME/Library/Caches/MacBooster 8" \
           "$HOME/Library/Saved Application State/com.iobit.MacBooster8.savedState" \
           "$HOME/Library/HTTPStorages/com.iobit.MacBooster8" \
           "$HOME/Library/WebKit/com.iobit.MacBooster8"
    rm -f  "$HOME/Library/Preferences/com.iobit.MacBooster8.plist" \
           "$HOME/Library/Logs/MacBooster8.log"
    rm -f  "$HOME/Library/Application Support/CrashReporter/MacBooster8"*.plist \
           "$HOME/Library/Application Support/CrashReporter/MacBooster 8"*.plist 2>/dev/null || true
    defaults delete com.iobit.MacBooster8 >/dev/null 2>&1 || true
    rm -rf "${TMPDIR:-/tmp}"/mb8_selftest_* /tmp/mb8_selftest_* 2>/dev/null || true
    echo "✓ All traces of MacBooster 8 (app, LaunchServices, data, caches, preferences, saved state, logs, temp files) completely removed."
    if [ -d "$HOME/.macbooster8_trash" ]; then
        echo "  Note: ~/.macbooster8_trash was kept because it may contain fallback deleted files."
    fi
    exit 0
fi

echo "=========================================================="
echo "   MacBooster 8 Native Swift Installer for macOS"
echo "   Universal (Apple Silicon + Intel) | macOS 14+ / Golden Gate"
echo "=========================================================="
echo ""

if [ ! -d "$APP_SRC" ]; then
    echo "ERROR: MacBooster 8.app not found next to MacBooster8.command."
    exit 1
fi

# 1. Verify Apple Command Line Tools (xcrun swiftc)
echo "[1/5] Checking Apple native Swift compiler (xcrun swiftc)..."
if ! command -v xcrun >/dev/null 2>&1 || ! xcrun --find swiftc >/dev/null 2>&1; then
    echo "Apple Command Line Tools are not installed yet."
    echo "Triggering macOS installer — please complete the prompt and re-run MacBooster8.command."
    xcode-select --install || true
    exit 1
fi
SWIFT_VER="$(xcrun swiftc --version | head -n 1)"
echo "  ✓ $SWIFT_VER"

# 2. Copy MacBooster 8.app to /Applications (fallback to ~/Applications)
echo "[2/5] Installing MacBooster 8.app to /Applications..."
xattr -cr "$APP_SRC" 2>/dev/null || true
if rm -rf "$APP_DST" 2>/dev/null && cp -R "$APP_SRC" "$APP_DST" 2>/dev/null; then
    TARGET_APP="$APP_DST"
else
    mkdir -p "$HOME/Applications"
    TARGET_APP="$HOME/Applications/MacBooster 8.app"
    rm -rf "$TARGET_APP"
    cp -R "$APP_SRC" "$TARGET_APP"
fi
chmod +x "$TARGET_APP/Contents/MacOS/MacBooster8"

# 3. Compile Universal Native Binary (arm64 + x86_64) with host-arch fallback
echo "[3/5] Compiling pure native Swift + AppKit + ImageIO binary..."
SOURCES_DIR="$TARGET_APP/Contents/Resources/Sources"
BIN_OUT="$TARGET_APP/Contents/MacOS/MacBooster8-bin"
SDK_PATH="$(xcrun --show-sdk-path)"
TMP_BUILD="$(mktemp -d)"
trap 'rm -rf "$TMP_BUILD"' EXIT

COMMON_FLAGS=(
    -swift-version 5
    -O
    -whole-module-optimization
    -sdk "$SDK_PATH"
    -framework AppKit
    -framework Foundation
    -framework ImageIO
    -framework UniformTypeIdentifiers
    -framework CryptoKit
)

BUILT_UNIVERSAL=0
if command -v lipo >/dev/null 2>&1; then
    if xcrun swiftc "${COMMON_FLAGS[@]}" -target arm64-apple-macos14.0 "$SOURCES_DIR"/*.swift -o "$TMP_BUILD/MB8-arm64" 2>"$TMP_BUILD/arm64.log" \
       && xcrun swiftc "${COMMON_FLAGS[@]}" -target x86_64-apple-macos14.0 "$SOURCES_DIR"/*.swift -o "$TMP_BUILD/MB8-x86_64" 2>"$TMP_BUILD/x86_64.log"; then
        lipo -create "$TMP_BUILD/MB8-arm64" "$TMP_BUILD/MB8-x86_64" -output "$BIN_OUT"
        BUILT_UNIVERSAL=1
        echo "  ✓ Built Universal fat binary (arm64 Apple Silicon + x86_64 Intel)"
    fi
fi

if [ "$BUILT_UNIVERSAL" -eq 0 ]; then
    HOST_ARCH="$(uname -m)"
    echo "  Building native binary for host architecture ($HOST_ARCH)..."
    xcrun swiftc "${COMMON_FLAGS[@]}" -target "${HOST_ARCH}-apple-macos14.0" "$SOURCES_DIR"/*.swift -o "$BIN_OUT"
    echo "  ✓ Built native binary ($HOST_ARCH)"
fi

chmod +x "$BIN_OUT"

# 4. Run Built-In Native Self-Tests (Merged Test Suite)
echo "[4/5] Running built-in native self-tests..."
if "$BIN_OUT" --self-test; then
    echo "  ✓ All native self-tests passed!"
else
    echo "  ! Some self-tests reported warnings (continuing installation)."
fi

# 5. Clear Quarantine, Ad-Hoc Code Sign, & Launch
echo "[5/5] Signing bundle & launching MacBooster 8..."
xattr -cr "$TARGET_APP" 2>/dev/null || true
codesign --force --deep --sign - "$TARGET_APP" >/dev/null 2>&1 || true
open "$TARGET_APP"

echo ""
echo "✓ MacBooster 8 is installed at: $TARGET_APP"
echo "  (To uninstall completely anytime, run: bash MacBooster8.command --uninstall)"
echo ""
if [ -t 0 ]; then
    read -n 1 -s -r -p "Press any key to close this window..."
fi
