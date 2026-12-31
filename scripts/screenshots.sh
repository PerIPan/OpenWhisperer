#!/bin/bash
# Draws the pictures for the README and the website: builds the app, and has it draw its own Settings
# window and overlay into PNG files (`--render-screenshots`). Works on a Mac without a display.
#
#   scripts/screenshots.sh <folder> [theme]     theme: lightglass, darkglass, autopaper, …
#
# With no theme named the pictures are in Light Glass, as those in the README are. That is this script's
# own choice, not the app's default: the default, Auto Glass (autoglass), follows the Mac, and such a
# theme, as Auto Paper (autopaper) is too, gives every picture twice, light and dark.
#
# The app is run from a folder shaped like its bundle, where its fonts, its logo and its hooks are, and
# with a home folder made for it, so that no setting of this Mac is read or changed.
set -euo pipefail

fail() { echo "screenshots.sh: $*" >&2; exit 1; }

[ $# -ge 1 ] && [ $# -le 2 ] && [ -n "$1" ] || fail "usage: scripts/screenshots.sh <folder> [theme]"
OUT="$1"; THEME="${2:-lightglass}"
case "$OUT" in /*) ;; *) OUT="$PWD/$OUT" ;; esac

# Never into the app's settings, whatever the folder is called: every folder above the new one is
# compared by what it is, not by its name (links, upper and lower case).
SETTINGS="$HOME/Library/Application Support/OpenWhisperer"
case "/$OUT/" in */../*) [ -d "$OUT" ] || fail "make $OUT first, or name it without \"..\"" ;; esac
[ ! -d "$OUT" ] || OUT="$(cd "$OUT" && pwd -P)"
above="$OUT"
while :; do
    [ "$above" -ef "$SETTINGS" ] && fail "$OUT is in Open Whisperer's settings folder; choose another"
    [ "$above" != / ] || break
    above="$(dirname "$above")"
done

ROOT="$(cd "$(dirname "$0")/.." && pwd -P)"

# The app takes its default for a theme it does not know, so an unknown one ends here, before anything
# is built or drawn. The names are the app's own: the cases of OWTheme, as they are written there.
THEMES="$(awk '/^public enum OWTheme: String/ { on = 1; next }
    on && $1 != "case" { exit }
    on { gsub(/"/, "", $NF); print $NF }' "$ROOT/app/Sources/OpenWhispererKit/OWTheme.swift")"
[ -n "$THEMES" ] || fail "the app's themes could not be read from OWTheme.swift"
known=
for name in $THEMES; do [ "$name" != "$THEME" ] || known=1; done
[ -n "$known" ] || fail "there is no theme \"$THEME\"; choose one of:" $THEMES

. "$ROOT/app/sdk-select.sh"
ow_use_buildable_sdk || exit 1
(cd "$ROOT/app" && swift build)

APP="$ROOT/app/.build/screenshots.app/Contents"
rm -rf "$ROOT/app/.build/screenshots.app"
mkdir -p "$APP/MacOS" "$APP/Resources"
cp "$ROOT/app/.build/debug/OpenWhisperer" "$APP/MacOS/"
# macOS draws the titlebar and its own controls by the SDK the binary records: without this the pictures
# show a look that no release has (see sdk-select.sh).
ow_record_sdk "$APP/MacOS/OpenWhisperer" || fail "the pictures would not look like a release"
cp "$ROOT/app/Resources/Info.plist" "$APP/"
cp "$ROOT"/app/Resources/*.ttf "$ROOT/app/Resources/AppIcon.icns" "$APP/Resources/"
cp -R "$ROOT/hooks" "$ROOT/pi" "$APP/Resources/"
# macOS does not start a changed binary that is not signed again.
said="$(codesign --force --sign - "$ROOT/app/.build/screenshots.app" 2>&1)" || fail "the app could not be signed: $said"

STAND_IN_HOME="$(mktemp -d "${TMPDIR:-/tmp}/ow-screenshots.XXXXXX")"
trap 'rm -rf "$STAND_IN_HOME"' EXIT
mkdir -p "$STAND_IN_HOME/Library/Application Support/OpenWhisperer"
printf '%s' "$THEME" > "$STAND_IN_HOME/Library/Application Support/OpenWhisperer/ui_theme"

CFFIXED_USER_HOME="$STAND_IN_HOME" "$APP/MacOS/OpenWhisperer" --render-screenshots "$OUT"
grep -qx "theme: $THEME" "$OUT/screenshots.txt" || fail "the app did not take the theme \"$THEME\"; the pictures are in another one"
echo "Pictures in $OUT"
