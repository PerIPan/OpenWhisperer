# Sourced by build-dmg.sh and scripts/screenshots.sh (and HookTests). Picks a macOS SDK the Command
# Line Tools can build the app with, and writes into the app which one that was (ow_record_sdk, below).
#
# Why the first: from macOS SDK 27, SwiftUI's @State is a macro implemented in the SwiftUIMacros compiler
# plugin. Full Xcode ships that plugin; the Command Line Tools (update of 15 Nov 2026) do not,
# so with their default SDK (27.2) the app target fails with "plugin for module SwiftUIMacros
# not found". An SDK below 27 still declares @State as a plain property wrapper.
#
# Acts only when all of these hold, and changes nothing otherwise:
#   - SDKROOT is not set (a caller's choice always wins),
#   - the active developer dir is the Command Line Tools (never with full Xcode),
#   - the default SDK is 27 or newer,
#   - libSwiftUIMacros.dylib is in none of the folders the Swift driver searches for plugins
#     (`swiftc -###` lists them: <dev>/usr{,/local}/lib/swift/host/plugins and
#     <sdk>/../../../Developer/usr{,/local}/lib/swift/host/plugins).
# Then it exports SDKROOT as the newest installed MacOSX*.sdk below 27, compared by the SDK's
# own version (SDKSettings.plist), not by name. With none installed it stops with a message.

# Prints the SDK's version from its SDKSettings.plist; fails if it has none or it isn't numeric.
ow_sdk_version() {
    local v
    v=$(/usr/libexec/PlistBuddy -c "Print Version" "$1/SDKSettings.plist" 2>/dev/null) || return 1
    [[ "$v" =~ ^[0-9]+(\.[0-9]+){0,2}$ ]] || return 1
    printf '%s\n' "$v"
}

# "26.5" -> 26005000, so versions compare as integers (26.10 > 26.5, unlike a string sort).
ow_sdk_rank() {
    local a b c
    IFS=. read -r a b c <<<"$1"
    echo $(( 10#${a:-0} * 1000000 + 10#${b:-0} * 1000 + 10#${c:-0} ))
}

# ow_pick_sdkroot <developer dir> <default SDK path>
# Prints the SDK to use, or nothing when the default is fine. Returns 1 when the default can't
# build the app and no SDK below 27 is installed (the reason goes to stderr).
ow_pick_sdkroot() {
    local dev="${1%/}" sdk="${2%/}" ver platform dir cand v best="" best_rank=-1 rank
    case "$dev" in */CommandLineTools) ;; *) return 0 ;; esac
    ver=$(ow_sdk_version "$sdk") || return 0
    [ "$(ow_sdk_rank "$ver")" -ge "$(ow_sdk_rank 27)" ] || return 0
    platform="$(cd "$sdk/../../.." 2>/dev/null && pwd)/Developer"
    for dir in "$dev/usr/lib/swift/host/plugins" "$dev/usr/local/lib/swift/host/plugins" \
               "$platform/usr/lib/swift/host/plugins" "$platform/usr/local/lib/swift/host/plugins"; do
        [ -e "$dir/libSwiftUIMacros.dylib" ] && return 0
    done
    for cand in "$dev"/SDKs/MacOSX*.sdk; do
        [ -d "$cand" ] || continue
        v=$(ow_sdk_version "$cand") || continue
        rank=$(ow_sdk_rank "$v")
        [ "$rank" -lt "$(ow_sdk_rank 27)" ] || continue
        if [ "$rank" -gt "$best_rank" ]; then best="$cand"; best_rank=$rank; fi
    done
    if [ -z "$best" ]; then
        echo "Error: the default macOS SDK ($ver) needs SwiftUI's macro plugin (SwiftUIMacros)." >&2
        echo "The Command Line Tools do not include it, and no macOS SDK below 27 is installed in $dev/SDKs." >&2
        echo "Install full Xcode, or set SDKROOT to a macOS SDK below 27." >&2
        return 1
    fi
    printf '%s\n' "$best"
}

# Exports SDKROOT when ow_pick_sdkroot picks an SDK, and says so in one line.
ow_use_buildable_sdk() {
    [ -n "${SDKROOT:-}" ] && return 0
    local dev sdk picked
    dev="${DEVELOPER_DIR:-$(xcode-select -p 2>/dev/null)}"
    sdk=$(xcrun --show-sdk-path 2>/dev/null) || return 0
    picked=$(ow_pick_sdkroot "$dev" "$sdk") || return 1
    [ -n "$picked" ] || return 0
    export SDKROOT="$picked"
    echo "Using $(basename "$picked"): the default SDK ($(ow_sdk_version "$sdk")) needs SwiftUI's macro plugin, which the Command Line Tools do not include."
}

# ow_record_sdk <binary>
# Writes into a binary which SDK it was built with, where it says an older one. Never lowers it.
#
# Why: from macOS 26 on, titlebars and the system's controls are drawn by that number. SwiftPM's default
# build engine of Swift 6.4.2 (swiftbuild) records the least macOS the app runs on (14.0) in its place,
# with the Command Line Tools and with the full Xcode 27.2 alike. Such an app had a lower titlebar, with
# the title in the middle, than the release of 2.3.0, which GitHub built with an older Swift and which
# records 26.2. Where the number is right already, nothing is changed. So this is for every build, a
# release's too: do not take it out "for releases".
#
# The SDK is the one swift build used: SDKROOT, or the default. The least macOS stays the binary's own.
# A changed binary has to be signed again, or macOS does not start it. Returns 1 when the number could
# not be read or written, and says why in one line; the binary is then as it was.
ow_record_sdk() {
    local app="${1##*/}" minos sdk used said
    command -v vtool >/dev/null || { echo "vtool is not installed: $app does not record the SDK it was built with." >&2; return 1; }
    used=$(ow_sdk_version "${SDKROOT:-$(xcrun --show-sdk-path 2>/dev/null)}") \
        || { echo "The version of the SDK could not be read: $app does not record it." >&2; return 1; }
    minos=$(vtool -show-build "$1" 2>/dev/null | awk '$1 == "minos" { print $2; exit }')
    sdk=$(vtool -show-build "$1" 2>/dev/null | awk '$1 == "sdk" { print $2; exit }')
    if ! [[ "$minos $sdk" =~ ^[0-9]+(\.[0-9]+){1,2}\ [0-9]+(\.[0-9]+){1,2}$ ]]; then
        echo "$app does not say which SDK it was built with." >&2; return 1
    fi
    [ "$(ow_sdk_rank "$sdk")" -lt "$(ow_sdk_rank "$used")" ] || return 0
    if ! said=$(vtool -set-build-version macos "$minos" "$used" -replace -output "$1.marked" "$1" 2>&1) \
        || ! mv -f "$1.marked" "$1"; then
        rm -f "$1.marked"
        echo "$app could not be given the SDK $used it was built with: $said" >&2; return 1
    fi
    echo "$app records macOS SDK $used, which built it (it said $sdk)."
}
