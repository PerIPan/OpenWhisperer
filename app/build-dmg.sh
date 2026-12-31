#!/bin/bash
# Build Open Whisperer .app bundle and package as .dmg
set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
BUILD_DIR="$SCRIPT_DIR/.build"
APP_NAME="OpenWhisperer"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
# Version is single-sourced from Info.plist (CFBundleShortVersionString) —
# bump it there (both keys) and the DMG name follows automatically.
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$SCRIPT_DIR/Resources/Info.plist")
DMG_NAME="OpenWhisperer-$VERSION"

# OW_NOTARIZE signs for release and uploads to Apple; OW_SIGN_ONLY=1 signs the same way and
# stops there, to try the release signature before the upload. Both need a real identity.
if [ -n "$OW_NOTARIZE$OW_SIGN_ONLY" ] && [ "${OW_SIGN_IDENTITY:--}" = "-" ]; then
    echo "Error: OW_NOTARIZE and OW_SIGN_ONLY need OW_SIGN_IDENTITY=\"Developer ID Application: …\"" >&2
    exit 1
fi

echo "=== Building Open Whisperer ==="

# Step 1: Build Swift binary. On a Mac with only the Command Line Tools, their default SDK (27+)
# can't build the app: pick an older one when needed (see sdk-select.sh). SDKROOT, if set, wins.
. "$SCRIPT_DIR/sdk-select.sh"
ow_use_buildable_sdk || exit 1
echo "Compiling Swift..."
cd "$SCRIPT_DIR"
swift build -c release 2>&1

BINARY="$SCRIPT_DIR/.build/release/OpenWhisperer"
if [ ! -f "$BINARY" ]; then
    echo "Error: Build failed — binary not found"
    exit 1
fi

# Step 2: Create .app bundle structure
echo "Creating app bundle..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources/hooks"
mkdir -p "$APP_BUNDLE/Contents/Resources/scripts"
mkdir -p "$APP_BUNDLE/Contents/Resources/pi"

# Copy binary
cp "$BINARY" "$APP_BUNDLE/Contents/MacOS/OpenWhisperer"
# So that macOS draws its windows as it draws a release's (see sdk-select.sh). It changes the binary, so
# it comes before the signing below. Without vtool the app is as good, and only looks different.
ow_record_sdk "$APP_BUNDLE/Contents/MacOS/OpenWhisperer" || true

# Copy SwiftPM resource bundles (e.g. swift-transformers Hub, swift-crypto) so
# `Bundle.module` resolves them at runtime. WhisperKit pulls these in; without them
# the packaged .app crashes on first model load. They are looked up via
# Bundle.main.resourceURL (= Contents/Resources). Statically-linked Swift code means
# no dylibs to copy — only these bundles.
for bundle in "$SCRIPT_DIR/.build/release/"*.bundle; do
    [ -e "$bundle" ] && cp -R "$bundle" "$APP_BUNDLE/Contents/Resources/"
done

# Copy Info.plist, icon, and fonts
cp "$SCRIPT_DIR/Resources/Info.plist" "$APP_BUNDLE/Contents/"
cp "$SCRIPT_DIR/Resources/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/"
cp "$SCRIPT_DIR/Resources/HankenGrotesk-wght.ttf" "$APP_BUNDLE/Contents/Resources/"
cp "$SCRIPT_DIR/Resources/Fraunces.ttf" "$APP_BUNDLE/Contents/Resources/"
# The licence texts THIRD_PARTY_NOTICES.md points to.
cp -R "$SCRIPT_DIR/Resources/licenses" "$APP_BUNDLE/Contents/Resources/"

# Step 3: Bundle the voice hooks (Claude/Codex + Antigravity), their shared logic, speak.sh,
# and the Pi extension
cp "$PROJECT_DIR/hooks/voice-context.sh" "$APP_BUNDLE/Contents/Resources/hooks/"
cp "$PROJECT_DIR/hooks/voice-shared.sh" "$APP_BUNDLE/Contents/Resources/hooks/"
cp "$PROJECT_DIR/hooks/agy-previnvocation.sh" "$APP_BUNDLE/Contents/Resources/hooks/"
cp "$PROJECT_DIR/scripts/speak.sh" "$APP_BUNDLE/Contents/Resources/scripts/"
cp "$PROJECT_DIR/pi/openwhisperer.ts" "$APP_BUNDLE/Contents/Resources/pi/"

# Make scripts executable
chmod +x "$APP_BUNDLE/Contents/Resources/hooks/voice-context.sh"
chmod +x "$APP_BUNDLE/Contents/Resources/hooks/voice-shared.sh"
chmod +x "$APP_BUNDLE/Contents/Resources/hooks/agy-previnvocation.sh"
chmod +x "$APP_BUNDLE/Contents/Resources/scripts/speak.sh"

# Step 4: Bundle jq — the hooks use it for JSON. Always jqlang's own release binary, pinned by
# sha256: it is self-contained. Through 2.1.0 this copied `which jq`, which on a build Mac with
# Homebrew is Homebrew's jq, linked to /opt/homebrew's libjq and libonig: it does not start on a
# Mac without Homebrew (macOS 14 has no /usr/bin/jq), so the hooks read no prompt and no reply
# was spoken there. The download is cached in .build so a rebuild needs no network.
ARCH=$(uname -m)
echo "Bundling jq..."
JQ_VERSION="1.8.2"
if [ "$ARCH" = "arm64" ]; then
    JQ_ASSET="jq-macos-arm64"; JQ_SHA256="2d75340ba57a4b4b4c8708a21c2dc8e958a48aaa8bba13b27f77f6e4c0eca07e"
else
    JQ_ASSET="jq-macos-amd64"; JQ_SHA256="e94b266e3c26690550006abe63152b782280f4e14374accdf04cbde844f00bc0"
fi
JQ_CACHE="$SCRIPT_DIR/.build/jq-$JQ_VERSION-$JQ_ASSET"
if [ ! -f "$JQ_CACHE" ] || [ "$(shasum -a 256 "$JQ_CACHE" | cut -d' ' -f1)" != "$JQ_SHA256" ]; then
    echo "Downloading jq $JQ_VERSION ($JQ_ASSET)..."
    curl -fLsS "https://github.com/jqlang/jq/releases/download/jq-$JQ_VERSION/$JQ_ASSET" -o "$JQ_CACHE.part"
    mv "$JQ_CACHE.part" "$JQ_CACHE"
fi
if [ "$(shasum -a 256 "$JQ_CACHE" | cut -d' ' -f1)" != "$JQ_SHA256" ]; then
    echo "ERROR: jq $JQ_VERSION ($JQ_ASSET) does not match its pinned sha256; not bundling it." >&2
    rm -f "$JQ_CACHE"
    exit 1
fi
cp "$JQ_CACHE" "$APP_BUNDLE/Contents/Resources/jq"
chmod +x "$APP_BUNDLE/Contents/Resources/jq"

# Step 5: Bundle Pocket TTS — the default English voice engine since 2.0.9 (see PocketTTS in the
# Kit). Kyutai's pinned macOS arm64 program (MIT) goes in Contents/Helpers and Heart's voice
# state in Resources/pocket; the model itself (~219 MB) is downloaded on first run. Every file is
# checked against its pin here, at BUILD time: signing below re-signs the program, so its bytes
# change, and from then on the app's own signature is what covers it. HookTests holds these pins
# equal to PocketTTS's. Any mismatch fails the build — never ship a program nobody checked.
POCKET_URL="https://github.com/kyutai-labs/pocket-tts/releases/download/v4.0.1/pocket-tts-3.3.0-aarch64-apple-darwin.tar.gz"
POCKET_TARBALL_SHA256="ee9ca6c7c000ee72c5846e3a8ba01d08f56636d94a614d2259c3f12b8fd69afa"
POCKET_PROGRAM_SHA256="447d95181e133b3fda268d248126041722cf1bdf767093f44f2a0d047ab192be"
POCKET_LICENSE_SHA256="23f18e03dc49df91622fe2a76176497404e46ced8a715d9d2b67a7446571cca3"
HEART_SHA256="60e5e6cbcac2f61554adcfc1ffd9830308802a3685db49489f5a14e8e65b5425"
POCKET_CACHE="$BUILD_DIR/pocket-cache"
POCKET_TARBALL="$POCKET_CACHE/pocket-tts-3.3.0-aarch64-apple-darwin.tar.gz"
POCKET_TOP="pocket-tts-3.3.0-aarch64-apple-darwin"

sha256_of() { shasum -a 256 "$1" | awk '{print $1}'; }
require_sha() {
    local got; got=$(sha256_of "$1")
    if [ "$got" != "$2" ]; then
        echo "Error: $1 is not the pinned file (sha256 $got, expected $2)"
        exit 1
    fi
}

echo "Bundling Pocket TTS..."
mkdir -p "$POCKET_CACHE"
if [ ! -f "$POCKET_TARBALL" ] || [ "$(sha256_of "$POCKET_TARBALL")" != "$POCKET_TARBALL_SHA256" ]; then
    rm -f "$POCKET_TARBALL"
    curl -LsSf --max-filesize 16777216 "$POCKET_URL" -o "$POCKET_TARBALL.part"
    mv "$POCKET_TARBALL.part" "$POCKET_TARBALL"
fi
require_sha "$POCKET_TARBALL" "$POCKET_TARBALL_SHA256"
POCKET_UNPACK=$(mktemp -d "$POCKET_CACHE/unpack.XXXXXX")
tar -xzf "$POCKET_TARBALL" -C "$POCKET_UNPACK" "$POCKET_TOP/pocket-tts" "$POCKET_TOP/LICENSE"
require_sha "$POCKET_UNPACK/$POCKET_TOP/pocket-tts" "$POCKET_PROGRAM_SHA256"
require_sha "$POCKET_UNPACK/$POCKET_TOP/LICENSE" "$POCKET_LICENSE_SHA256"
mkdir -p "$APP_BUNDLE/Contents/Helpers" "$APP_BUNDLE/Contents/Resources/pocket"
cp "$POCKET_UNPACK/$POCKET_TOP/pocket-tts" "$APP_BUNDLE/Contents/Helpers/pocket-tts"
cp "$POCKET_UNPACK/$POCKET_TOP/LICENSE" "$APP_BUNDLE/Contents/Resources/pocket/LICENSE-pocket-tts.txt"
# The Rust crates' notices — generated from the release's Cargo.lock (scripts/pocket-licences/).
cp "$SCRIPT_DIR/Resources/pocket/THIRD_PARTY_LICENSES-pocket-tts.txt" "$APP_BUNDLE/Contents/Resources/pocket/"
chmod 755 "$APP_BUNDLE/Contents/Helpers/pocket-tts"
xattr -c "$APP_BUNDLE/Contents/Helpers/pocket-tts" 2>/dev/null || true
rm -rf "$POCKET_UNPACK"
require_sha "$SCRIPT_DIR/Resources/pocket/heart.safetensors" "$HEART_SHA256"
cp "$SCRIPT_DIR/Resources/pocket/heart.safetensors" "$APP_BUNDLE/Contents/Resources/pocket/heart.safetensors"
cp "$PROJECT_DIR/THIRD_PARTY_NOTICES.md" "$APP_BUNDLE/Contents/Resources/THIRD_PARTY_NOTICES.md"

# Step 6: Code sign
# The signing identity is configurable via OW_SIGN_IDENTITY so the same script
# serves three cases:
#   unset / "-"                    → ad-hoc (default). Portable, but the cdhash
#                                    changes every build, so macOS drops the
#                                    app's Accessibility + Microphone TCC grants
#                                    on every rebuild.
#   "OpenWhisperer Dev"            → a stable local self-signed cert. TCC keys
#                                    grants on the signature's designated
#                                    requirement (constant across rebuilds), so
#                                    permissions persist. The fix for local dev.
#   "Developer ID Application: …"  → release signing. Pair with OW_NOTARIZE=1
#                                    (and OW_NOTARIZE_PROFILE) to produce a
#                                    hardened-runtime, notarized, stapled DMG
#                                    that runs on other Macs without Gatekeeper
#                                    warnings. Requires a paid Apple Developer
#                                    account; left to whoever ships releases.
SIGN_IDENTITY="${OW_SIGN_IDENTITY:--}"
echo "Code signing with identity: $SIGN_IDENTITY"

if [ -n "$OW_NOTARIZE$OW_SIGN_ONLY" ]; then
    # Release path: hardened runtime + entitlements + secure timestamp.
    # Sign the bundled jq (nested Mach-O) first — notarization rejects unsigned
    # or un-hardened nested code — then the outer bundle.
    ENTITLEMENTS="$SCRIPT_DIR/Resources/OpenWhisperer.entitlements"
    codesign --force --options runtime --timestamp \
        --sign "$SIGN_IDENTITY" "$APP_BUNDLE/Contents/Resources/jq"
    codesign --force --options runtime --timestamp \
        --sign "$SIGN_IDENTITY" "$APP_BUNDLE/Contents/Helpers/pocket-tts"
    codesign --force --options runtime --timestamp \
        --entitlements "$ENTITLEMENTS" \
        --sign "$SIGN_IDENTITY" "$APP_BUNDLE"
else
    # Ad-hoc or stable-dev local build: plain signature, no hardened runtime
    # (not needed to run locally or to keep TCC grants; only notarization needs it).
    # The helper explicitly first, so its signature never depends on --deep's traversal rules.
    codesign --force --sign "$SIGN_IDENTITY" "$APP_BUNDLE/Contents/Helpers/pocket-tts"
    codesign --force --deep --sign "$SIGN_IDENTITY" "$APP_BUNDLE"
fi

echo ""
echo "App bundle created: $APP_BUNDLE"

# Step 7: Create DMG
echo "Creating DMG..."
DMG_TMP="$BUILD_DIR/dmg-staging"
DMG_OUTPUT="$BUILD_DIR/$DMG_NAME.dmg"
rm -rf "$DMG_TMP" "$DMG_OUTPUT"
mkdir -p "$DMG_TMP"

cp -R "$APP_BUNDLE" "$DMG_TMP/"

# Add Applications symlink for drag-to-install
ln -s /Applications "$DMG_TMP/Applications"

hdiutil create -volname "$APP_NAME" \
    -srcfolder "$DMG_TMP" \
    -ov -format UDZO \
    "$DMG_OUTPUT"

rm -rf "$DMG_TMP"

# Step 8: Notarize + staple (release only).
# Gated on OW_NOTARIZE so local/ad-hoc builds skip it entirely. Requires a paid
# Apple Developer account and a stored notarytool credential profile, created once:
#   xcrun notarytool store-credentials "<profile>" \
#       --apple-id <id> --team-id <team> --password <app-specific-password>
# then build with: OW_SIGN_IDENTITY="Developer ID Application: …" \
#                  OW_NOTARIZE=1 OW_NOTARIZE_PROFILE="<profile>" ./build-dmg.sh
# Untested locally (no Developer ID account here); verify on the release machine.
if [ -n "$OW_NOTARIZE" ] && [ -z "$OW_SIGN_ONLY" ]; then
    PROFILE="${OW_NOTARIZE_PROFILE:?OW_NOTARIZE set but OW_NOTARIZE_PROFILE is empty}"
    echo "Notarizing $DMG_OUTPUT (profile: $PROFILE)..."
    xcrun notarytool submit "$DMG_OUTPUT" --keychain-profile "$PROFILE" --wait
    echo "Stapling ticket..."
    xcrun stapler staple "$DMG_OUTPUT"
    xcrun stapler validate "$DMG_OUTPUT"
fi

echo ""
echo "=== Done ==="
echo "DMG: $DMG_OUTPUT"
echo "App: $APP_BUNDLE"
echo ""
echo "To install: open the DMG and drag OpenWhisperer to Applications"
