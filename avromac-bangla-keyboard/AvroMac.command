#!/bin/bash
set -euo pipefail

APP_NAME="AvroMac"
BUNDLE_ID="com.avro.inputmethod.AvroMac"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SRC_APP="$SCRIPT_DIR/${APP_NAME}.app"
INSTALL_DIR="$HOME/Library/Input Methods"
DEST_APP="$INSTALL_DIR/${APP_NAME}.app"


# --- Uninstall Mode ---
if [[ "${1:-}" == "--uninstall" || "${1:-}" == "-u" || "${1:-}" == "uninstall" ]]; then
    echo "=========================================================="
    echo "   AvroMac Uninstaller (Zero-Trace Cleanup)"
    echo "=========================================================="

    # 1. Disable & unselect AvroMac in macOS Text Input Sources / HIToolbox
    echo "[1/5] Removing AvroMac from macOS Input Sources..."
    if command -v xcrun >/dev/null 2>&1 && xcrun --find swift >/dev/null 2>&1; then
        xcrun swift -e '
        import Carbon
        import Foundation
        let bundleID = CommandLine.arguments[1]
        if let list = TISCreateInputSourceList(nil, true)?.takeRetainedValue() as? [TISInputSource] {
            var switched = false
            for src in list {
                let id = TISGetInputSourceProperty(src, kTISPropertyInputSourceID).map {
                    Unmanaged<CFString>.fromOpaque($0).takeUnretainedValue() as String
                } ?? ""
                let bid = TISGetInputSourceProperty(src, kTISPropertyBundleID).map {
                    Unmanaged<CFString>.fromOpaque($0).takeUnretainedValue() as String
                } ?? ""
                if id.hasPrefix(bundleID) || bid == bundleID {
                    let isSelected = TISGetInputSourceProperty(src, kTISPropertyInputSourceIsSelected).map {
                        CFBooleanGetValue(Unmanaged<CFBoolean>.fromOpaque($0).takeUnretainedValue())
                    } ?? false
                    if isSelected && !switched {
                        let usProps = [kTISPropertyInputSourceID: "com.apple.keylayout.US" as CFString] as CFDictionary
                        if let usList = TISCreateInputSourceList(usProps, false)?.takeRetainedValue() as? [TISInputSource],
                           let us = usList.first {
                            _ = TISSelectInputSource(us)
                            switched = true
                        }
                    }
                    _ = TISDisableInputSource(src)
                }
            }
        }
        let domain = "com.apple.HIToolbox" as CFString
        for key in ["AppleEnabledInputSources", "AppleSelectedInputSources", "AppleInputSourceHistory"] {
            let cfKey = key as CFString
            if let arr = CFPreferencesCopyAppValue(cfKey, domain) as? [[String: Any]] {
                let filtered = arr.filter { ($0["Bundle ID"] as? String) != bundleID }
                if filtered.count != arr.count {
                    CFPreferencesSetAppValue(cfKey, filtered as CFArray, domain)
                }
            }
        }
        CFPreferencesAppSynchronize(domain)
        ' "$BUNDLE_ID" >/dev/null 2>&1 || true
    fi

    # 2. Stop running AvroMac processes
    echo "[2/5] Stopping any running AvroMac processes..."
    killall "$APP_NAME" 2>/dev/null || true
    pkill -x "$APP_NAME" 2>/dev/null || true
    pkill -f "${APP_NAME}.app/Contents/MacOS/${APP_NAME}" 2>/dev/null || true
    sleep 0.3
    pkill -9 -x "$APP_NAME" 2>/dev/null || true

    # 3. Unregister bundles from LaunchServices
    echo "[3/5] Unregistering from LaunchServices..."
    LSREG="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
    CACHE_DIR="$HOME/Library/Caches/$BUNDLE_ID"
    APP_SUPPORT_DIR="$HOME/Library/Application Support/$APP_NAME"
    FONT_MANIFEST="$APP_SUPPORT_DIR/installed-fonts.txt"
    if [ -x "$LSREG" ]; then
        for app_path in \
            "$DEST_APP" \
            "/Library/Input Methods/${APP_NAME}.app" \
            "$CACHE_DIR/${APP_NAME}.app" \
            "/Applications/${APP_NAME}.app" \
            "$HOME/Applications/${APP_NAME}.app"; do
            if [ -e "$app_path" ]; then
                "$LSREG" -u "$app_path" >/dev/null 2>&1 || true
            fi
        done
    fi

    # 4. Remove app bundles, installed fonts tracked by manifest, and all traces
    echo "[4/5] Removing app bundle, caches, preferences, logs & temp files..."
    if [ -f "$FONT_MANIFEST" ]; then
        while IFS= read -r font_path; do
            [ -n "$font_path" ] && rm -f "$font_path"
        done < "$FONT_MANIFEST"
    fi
    rm -rf "$DEST_APP" \
           "$HOME/Applications/${APP_NAME}.app" \
           "$CACHE_DIR" \
           "$HOME/Library/Caches/${APP_NAME}" \
           "$APP_SUPPORT_DIR" \
           "$HOME/Library/Application Support/${BUNDLE_ID}" \
           "$HOME/Library/Saved Application State/${BUNDLE_ID}.savedState" \
           "$HOME/Library/HTTPStorages/${BUNDLE_ID}" \
           "$HOME/Library/WebKit/${BUNDLE_ID}" \
           "$HOME/Library/Logs/${APP_NAME}.log" \
           "$HOME/Library/Preferences/${BUNDLE_ID}.plist"
    rm -f "$HOME/Library/Application Support/CrashReporter/${APP_NAME}_"*.plist 2>/dev/null || true
    rm -rf /Library/Input\ Methods/"${APP_NAME}.app" 2>/dev/null || true
    rm -rf /Applications/"${APP_NAME}.app" 2>/dev/null || true
    defaults delete "$BUNDLE_ID" >/dev/null 2>&1 || true
    for plist in "$HOME/Library/Preferences/com.avro.tests."*.plist; do
        [ -e "$plist" ] || continue
        domain="$(basename "$plist" .plist)"
        defaults delete "$domain" >/dev/null 2>&1 || true
        rm -f "$plist"
    done
    rm -rf "${TMPDIR:-/tmp}"/avromac-* /tmp/avromac-* "$INSTALL_DIR"/.avromac-build.* 2>/dev/null || true

    # 5. Refresh Text Input menu bar cache
    echo "[5/5] Refreshing macOS input menu cache..."
    killall TextInputMenuAgent TextInputSwitcher 2>/dev/null || true

    echo ""
    echo "✓ AvroMac has been completely uninstalled (zero leftover traces)."
    if [ -d "/Library/Input Methods/${APP_NAME}.app" ]; then
        echo "  Note: A system-wide copy still exists at /Library/Input Methods/${APP_NAME}.app (remove with sudo rm -rf)."
    fi
    echo "  Log out and log back in if 'Avro Keyboard' still appears in System Settings."
    exit 0
fi

# --- Test Mode ---
if [[ "${1:-}" == "--test" || "${1:-}" == "test" ]]; then
    echo "=========================================================="
    echo "   AvroMac Native Swift Test Suite"
    echo "=========================================================="
    TEST_SRC="$SRC_APP/Contents/Resources/Sources"
    TEST_RUNNER="$SRC_APP/Contents/Resources/Tests/AvroTestRunner.swift"
    TMP_TEST="$(mktemp -d /tmp/avromac-test.XXXXXX)"
    test_id="com.avro.tests.$(uuidgen)"
    cleanup_test() {
        rm -rf "$TMP_TEST"
        defaults delete "$test_id.settings" >/dev/null 2>&1 || true
        rm -f "$HOME/Library/Preferences/${test_id}.plist" "$HOME/Library/Preferences/${test_id}.settings.plist"
    }
    trap cleanup_test EXIT
    # InputMethodKit needs a real application bundle. Isolate the test server
    # from any installed keyboard, including its connection and preferences.
    test_app="$TMP_TEST/AvroMac.app"
    cp -R "$SRC_APP" "$test_app"
    xattr -cr "$test_app" 2>/dev/null || true
    plutil -replace CFBundleIdentifier -string "$test_id" "$test_app/Contents/Info.plist"
    plutil -replace InputMethodConnectionName -string "${test_id}_Connection" "$test_app/Contents/Info.plist"
    xcrun swiftc -target "$(uname -m)-apple-macos14.0" \
        -framework Cocoa -framework AppKit -framework InputMethodKit -framework ImageIO -lsqlite3 \
        "$TEST_SRC/BanglaChars.swift" "$TEST_SRC"/Avro*.swift "$TEST_RUNNER" -o "$TMP_TEST/avro-tests"
    rm -f "$test_app/Contents/MacOS/AvroMac"
    mv "$TMP_TEST/avro-tests" "$test_app/Contents/MacOS/AvroMac"
    chmod 755 "$test_app/Contents/MacOS/AvroMac"
    xattr -cr "$test_app" 2>/dev/null || true
    codesign --force --sign - "$test_app"
    codesign --verify --deep --strict "$test_app"
    AVRO_TEST_DEFAULTS_SUITE="$test_id.settings" "$test_app/Contents/MacOS/AvroMac"
    exit 0
fi

# --- Install Mode ---
echo "=========================================================="
echo "   AvroMac Native Swift Installer for macOS"
echo "   Universal (Apple Silicon + Intel) | macOS 14+ / Golden Gate"
echo "=========================================================="
echo ""

echo "[1/5] Checking Apple native Swift compiler (xcrun swiftc)..."
if ! command -v xcrun >/dev/null 2>&1 || ! xcrun --find swiftc >/dev/null 2>&1; then
    echo "  Xcode Command Line Tools not found. Launching Apple's installer..."
    xcode-select --install 2>/dev/null || true
    echo "  Please complete installation and re-run: bash AvroMac.command"
    exit 1
fi
SWIFT_VER="$(xcrun swiftc --version | head -n 1)"
echo "  ✓ $SWIFT_VER"

# Compile and verify a staged bundle before disturbing an installed keyboard.
echo "[2/5] Preparing ${APP_NAME}.app..."
mkdir -p "$INSTALL_DIR"
TMP_BUILD="$(mktemp -d "$INSTALL_DIR/.avromac-build.XXXXXX")"
trap 'rm -rf "$TMP_BUILD"' EXIT
STAGED_APP="$TMP_BUILD/AvroMac.app"
cp -R "$SRC_APP" "$STAGED_APP"
xattr -cr "$STAGED_APP" 2>/dev/null || true
DEST_EXEC="$STAGED_APP/Contents/MacOS/$APP_NAME"
rm -f "$DEST_EXEC"
SWIFT_FILES=("$STAGED_APP/Contents/Resources/Sources/"*.swift)

echo "[3/5] Compiling native Swift input method..."
COMMON_FLAGS=(
    -O
    -framework Cocoa
    -framework AppKit
    -framework InputMethodKit
    -framework ImageIO
    -lsqlite3
)

HOST_ARCH="$(uname -m)"

if xcrun swiftc "${COMMON_FLAGS[@]}" -target arm64-apple-macos14.0 "${SWIFT_FILES[@]}" -o "$TMP_BUILD/AvroMac-arm64" 2>"$TMP_BUILD/arm64.log"    && xcrun swiftc "${COMMON_FLAGS[@]}" -target x86_64-apple-macos14.0 "${SWIFT_FILES[@]}" -o "$TMP_BUILD/AvroMac-x86_64" 2>"$TMP_BUILD/x86_64.log"; then
    lipo -create "$TMP_BUILD/AvroMac-arm64" "$TMP_BUILD/AvroMac-x86_64" -output "$DEST_EXEC"
    echo "  ✓ Compiled Universal binary (arm64 + x86_64)"
else
    echo "  Building native binary for host architecture (${HOST_ARCH})..."
    xcrun swiftc "${COMMON_FLAGS[@]}" -target "${HOST_ARCH}-apple-macos14.0" "${SWIFT_FILES[@]}" -o "$DEST_EXEC"
    echo "  ✓ Compiled native binary (${HOST_ARCH})"
fi
chmod 755 "$DEST_EXEC"

echo "[4/5] Verifying and installing the keyboard and Bangla fonts..."
xattr -cr "$STAGED_APP" 2>/dev/null || true
codesign --force --sign - "$STAGED_APP"
codesign --verify --deep --strict "$STAGED_APP"
killall "$APP_NAME" 2>/dev/null || true
if [[ -e "$DEST_APP" ]]; then mv "$DEST_APP" "$TMP_BUILD/previous.app"; fi
if ! mv "$STAGED_APP" "$DEST_APP"; then
    if [[ -d "$TMP_BUILD/previous.app" ]]; then
        trap - EXIT
        mv "$TMP_BUILD/previous.app" "$DEST_APP"
        rm -rf "$TMP_BUILD"
    fi
    exit 1
fi
xattr -cr "$DEST_APP" 2>/dev/null || true
if [ -d "$DEST_APP/Contents/Resources/fonts" ]; then
    mkdir -p "$HOME/Library/Fonts" "$HOME/Library/Application Support/$APP_NAME"
    FONT_MANIFEST="$HOME/Library/Application Support/$APP_NAME/installed-fonts.txt"
    for font_src in "$DEST_APP/Contents/Resources/fonts/"*.ttf; do
        [ -f "$font_src" ] || continue
        font_dst="$HOME/Library/Fonts/$(basename "$font_src")"
        if [ ! -e "$font_dst" ]; then
            cp "$font_src" "$font_dst"
            xattr -cr "$font_dst" 2>/dev/null || true
            if ! grep -Fqx "$font_dst" "$FONT_MANIFEST" 2>/dev/null; then
                echo "$font_dst" >> "$FONT_MANIFEST"
            fi
        fi
    done
fi

echo "[5/5] Registering Input Method & App Icons with macOS..."
LSREG="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
if [ -x "$LSREG" ]; then
    "$LSREG" -u "$DEST_APP" >/dev/null 2>&1 || true
    "$LSREG" -f "$DEST_APP" >/dev/null 2>&1 || true
fi
# Immediately register with Text Input Sources (Carbon TISRegisterInputSource) & refresh Input Menu cache
xcrun swift -e 'import Carbon; import Foundation; TISRegisterInputSource(URL(fileURLWithPath: CommandLine.arguments[1]) as CFURL)' "$DEST_APP" >/dev/null 2>&1 || true
killall TextInputMenuAgent TextInputSwitcher 2>/dev/null || true

echo ""
echo "=========================================================="
echo "   ✓ AvroMac 1.1.0 Installed Successfully!"
echo "=========================================================="
echo ""
echo "How to enable Avro Keyboard on macOS:"
echo "  1. Open System Settings -> Keyboard -> Text Input -> Input Sources -> Edit..."
echo "  2. Click '+', search for 'Bangla' or 'Avro Keyboard', and click Add."
echo "     (If it does not appear immediately, log out and log back in once.)"
echo "  3. Switch input sources with Globe (fn) or Control + Space."
echo "  4. Click the 'অ' icon in the menu bar to switch between Avro Phonetic,"
echo "     Probhat, National (Jatiya), Avro Easy, Bornona, or Munir Optima."
echo ""
