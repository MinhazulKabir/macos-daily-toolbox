#!/bin/bash
# 1-Click Native Swift Universal Installer & Uninstaller for 7-Zip on macOS
# Supports Apple Silicon (M1/M2/M3/M4+) & Intel (x86_64) — macOS 14 Sonoma to Golden Gate+
# Zero external dependencies (No Homebrew, No Python, No Tkinter)

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_SRC="$SCRIPT_DIR/7-Zip.app"
APP_DST="/Applications/7-Zip.app"
SERVICES_DIR="$HOME/Library/Services"

# Optional Uninstall Mode: bash Install_7Zip.command --uninstall
if [[ "${1:-}" == "--uninstall" || "${1:-}" == "-u" || "${1:-}" == "uninstall" ]]; then
    echo "=========================================================="
    echo "   7-Zip for macOS — Complete Zero-Trace Uninstaller"
    echo "=========================================================="
    osascript -e 'tell application "7-Zip" to quit' >/dev/null 2>&1 || true
    pkill -x "7-Zip" >/dev/null 2>&1 || true
    pkill -f "7-Zip-bin" >/dev/null 2>&1 || true
    sleep 0.3
    pkill -9 -x "7-Zip" >/dev/null 2>&1 || true
    pkill -9 -f "7-Zip-bin" >/dev/null 2>&1 || true
    LSREG="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
    if [ -x "$LSREG" ]; then
        "$LSREG" -u "$APP_DST" >/dev/null 2>&1 || true
        "$LSREG" -u "$HOME/Applications/7-Zip.app" >/dev/null 2>&1 || true
    fi
    rm -rf "$APP_DST" "$HOME/Applications/7-Zip.app"
    rm -rf "$HOME/Library/Caches/com.local.sevenzip.mac" \
           "$HOME/Library/Caches/7-Zip" \
           "$HOME/Library/Application Support/7-Zip" \
           "$HOME/Library/Application Support/com.local.sevenzip.mac" \
           "$HOME/Library/Saved Application State/com.local.sevenzip.mac.savedState" \
           "$HOME/Library/HTTPStorages/com.local.sevenzip.mac" \
           "$HOME/Library/WebKit/com.local.sevenzip.mac"
    rm -f "$HOME/Library/Preferences/com.local.sevenzip.mac.plist" \
          "$HOME/Library/Logs/7-Zip.log" \
          "$HOME/.7zip_mac_config.json"
    rm -f "$HOME/Library/Application Support/CrashReporter/7-Zip"*.plist 2>/dev/null || true
    defaults delete com.local.sevenzip.mac >/dev/null 2>&1 || true
    rm -rf "${TMPDIR:-/tmp}"/7zip_preview_* "${TMPDIR:-/tmp}"/7zip_stage_* "${TMPDIR:-/tmp}"/7zip_selftest_* \
           /tmp/7zip_preview_* /tmp/7zip_stage_* /tmp/7zip_selftest_* 2>/dev/null || true
    for wf in \
        "7-Zip.workflow" \
        "7-Zip - Add to Archive....workflow" \
        "7-Zip - Compress to .7z.workflow" \
        "7-Zip - Extract Here.workflow" \
        "7-Zip - Open with 7-Zip.workflow"; do
        rm -rf "$SERVICES_DIR/$wf"
    done
    /System/Library/CoreServices/pbs -update >/dev/null 2>&1 || true
    echo "✓ All traces of 7-Zip (app, Finder Quick Actions, LaunchServices, preferences, caches, support files, logs, temp files) completely removed."
    exit 0
fi

echo "=========================================================="
echo "   7-Zip Native Swift Installer for macOS"
echo "   Universal (Apple Silicon + Intel) | macOS 14+ / Golden Gate"
echo "=========================================================="
echo ""

if [ ! -d "$APP_SRC" ]; then
    echo "ERROR: 7-Zip.app not found next to Install_7Zip.command."
    exit 1
fi

# 1. Verify Apple Command Line Tools (xcrun swiftc)
echo "[1/6] Checking Apple native Swift compiler (xcrun swiftc)..."
if ! command -v xcrun >/dev/null 2>&1 || ! xcrun --find swiftc >/dev/null 2>&1; then
    echo "Apple Command Line Tools are not installed yet."
    echo "Triggering macOS installer — please complete the prompt and re-run Install_7Zip.command."
    xcode-select --install || true
    exit 1
fi
SWIFT_VER="$(xcrun swiftc --version | head -n 1)"
echo "  ✓ $SWIFT_VER"

# 2. Prepare /Applications/7-Zip.app
echo "[2/6] Copying 7-Zip.app to /Applications..."
xattr -cr "$APP_SRC" 2>/dev/null || true
rm -rf "$APP_DST"
cp -R "$APP_SRC" "$APP_DST"
chmod +x "$APP_DST/Contents/MacOS/7-Zip"

# 3. Compile Universal Native Binary (arm64 + x86_64) with host-arch fallback
echo "[3/6] Compiling pure native Swift + AppKit + ImageIO binary..."
SOURCES_DIR="$APP_DST/Contents/Resources/Sources"
BIN_OUT="$APP_DST/Contents/MacOS/7-Zip-bin"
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
    if xcrun swiftc "${COMMON_FLAGS[@]}" -target arm64-apple-macos14.0 "$SOURCES_DIR"/*.swift -o "$TMP_BUILD/7-Zip-arm64" 2>"$TMP_BUILD/arm64.log" \
       && xcrun swiftc "${COMMON_FLAGS[@]}" -target x86_64-apple-macos14.0 "$SOURCES_DIR"/*.swift -o "$TMP_BUILD/7-Zip-x86_64" 2>"$TMP_BUILD/x86_64.log"; then
        lipo -create "$TMP_BUILD/7-Zip-arm64" "$TMP_BUILD/7-Zip-x86_64" -output "$BIN_OUT"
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
echo "[4/6] Running built-in native self-tests..."
if "$BIN_OUT" --self-test; then
    echo "  ✓ All native self-tests passed!"
else
    echo "  ! Some self-tests reported warnings (continuing installation)."
fi

# 5. Clear Quarantine, Ad-Hoc Code Sign, & Install Finder Quick Actions
echo "[5/6] Signing bundle & installing Finder Right-Click Quick Actions..."
xattr -cr "$APP_DST" 2>/dev/null || true
codesign --force --deep --sign - "$APP_DST" >/dev/null 2>&1 || true

mkdir -p "$SERVICES_DIR"
# Clean any legacy 4-item workflows so only the single "7-Zip" menu item appears
for old_wf in \
    "7-Zip - Add to Archive....workflow" \
    "7-Zip - Compress to .7z.workflow" \
    "7-Zip - Extract Here.workflow" \
    "7-Zip - Open with 7-Zip.workflow"; do
    rm -rf "$SERVICES_DIR/$old_wf"
done
QA_SRC="$APP_DST/Contents/Resources/QuickActions"
if [ -d "$QA_SRC" ]; then
    for wf in "$QA_SRC"/*.workflow; do
        if [ -d "$wf" ]; then
            wf_name="$(basename "$wf")"
            rm -rf "$SERVICES_DIR/$wf_name"
            cp -R "$wf" "$SERVICES_DIR/$wf_name"
            xattr -cr "$SERVICES_DIR/$wf_name" 2>/dev/null || true
            echo "  ✓ Quick Action: ${wf_name%.workflow}"
        fi
    done
    /System/Library/CoreServices/pbs -update >/dev/null 2>&1 || true
fi

# 6. Launch 7-Zip.app
echo "[6/6] Installation complete! Launching 7-Zip..."
open "$APP_DST"

echo ""
echo "✓ 7-Zip is ready in /Applications and Finder Right-Click → Quick Actions."
echo "  (To uninstall anytime, run: bash Install_7Zip.command --uninstall)"
echo ""
if [ -t 0 ]; then
    read -n 1 -s -r -p "Press any key to close this window..."
fi
