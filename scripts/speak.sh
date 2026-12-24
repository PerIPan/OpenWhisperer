#!/bin/bash
# Speaks text via the local native TTS server (synchronous CLI utility).
# Usage: echo "text" | ./speak.sh  OR  ./speak.sh "text to speak"
#
# This blocks until playback finishes: it synthesizes the whole clip (POST /v1/audio/speech → WAV)
# then plays it with afplay. Agents never call it: Claude Code, Codex and Antigravity use the
# app's `speak` MCP tool and the Pi extension POSTs /v1/audio/play, both for sentence-streamed
# in-app playback; speak.sh stays a simple blocking helper.
#
# Exit status: 0 when the clip played (or there was no text); 1 when nothing was spoken, with the
# reason on stderr: no server answering, an error answer (the 500 the app gives when Pocket can't
# say the text, e.g. its model is still downloading), no jq, or afplay failing.

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

# The port the app's server last bound (Settings → Advanced), else 8000. As in hooks/voice-shared.sh.
TTS_PORT=$(tr -d '[:space:]' 2>/dev/null < "$HOME/Library/Application Support/OpenWhisperer/tts_port")
case "$TTS_PORT" in ''|*[!0-9]*|??????*) TTS_PORT=8000 ;; esac
[ "$TTS_PORT" -ge 1024 ] && [ "$TTS_PORT" -le 65535 ] || TTS_PORT=8000
TTS_URL="${TTS_URL:-http://localhost:$TTS_PORT/v1/audio/speech}"
# Unset: no voice in the request, so the app uses the one chosen in Settings (Heart by default).
# A Pocket voice id (pocket:heart, pocket:de:jane); an old Kokoro or Supertonic-3 id (both engines
# removed, owner, 3 Nov 2026) is spoken in the closest Pocket voice.
VOICE="${TTS_VOICE:-}"

not_spoken() {
  echo "speak.sh: not spoken: $1" >&2
  exit 1
}

if [ -n "$1" ]; then
  TEXT="$*"
else
  TEXT=$(cat)
fi

[ -z "$TEXT" ] && exit 0

# Find jq (system, then the one bundled in the app's Resources, next to scripts/).
if ! command -v jq >/dev/null 2>&1; then
  BUNDLED_JQ="$(dirname "$SCRIPT_DIR")/jq"
  [ -x "$BUNDLED_JQ" ] || not_spoken "jq not found (macOS 14 has none: brew install jq)"
  PATH="$(dirname "$BUNDLED_JQ"):$PATH"
fi

# Truncate very long text to avoid timeout
TEXT="${TEXT:0:2000}"

# No suffix after the Xs: macOS mktemp replaces only trailing Xs, so "tts_XXXXXX.wav" was one
# fixed name, and a single leftover file made every later run fail. afplay reads the format
# from the data, not the name.
TMPFILE=$(mktemp "${TMPDIR:-/tmp}/tts_XXXXXX") || not_spoken "could not create a temporary file"
trap 'rm -f "$TMPFILE"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

BODY=$(jq -n --arg t "$TEXT" --arg v "$VOICE" \
  'if $v == "" then {input: $t} else {input: $t, voice: $v} end') \
  || not_spoken "jq could not build the request"

HTTP_CODE=$(curl -s -X POST "$TTS_URL" \
  -H "Content-Type: application/json" \
  -d "$BODY" \
  -o "$TMPFILE" -w '%{http_code}' 2>/dev/null)
CURL_RC=$?

if [ -z "$HTTP_CODE" ] || [ "$HTTP_CODE" = "000" ]; then
  not_spoken "no answer from $TTS_URL (is Open Whisperer running?)"
elif [ "$HTTP_CODE" != "200" ]; then
  # A 500 is usually the voice's model still downloading, or a language Pocket TTS has no
  # model for: Settings → General and Voice show which.
  not_spoken "the server answered HTTP $HTTP_CODE $(head -c 200 "$TMPFILE" 2>/dev/null) (see Settings → General: a voice model may still be downloading)"
elif [ "$CURL_RC" -ne 0 ]; then
  not_spoken "the request to $TTS_URL failed (curl exit $CURL_RC)"
fi

afplay -v "${TTS_VOLUME:-1}" "$TMPFILE" 2>/dev/null || not_spoken "afplay could not play the audio"
