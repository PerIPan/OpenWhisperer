#!/bin/bash
# Shared logic for OpenWhisperer's voice-turn hooks: response-mode resolution, voice_turn
# hash-match-and-claim, style/voice/persona resolution, and nudge-sentence construction.
# Sourced by hooks/voice-context.sh (Claude Code + Codex UserPromptSubmit) and
# hooks/agy-previnvocation.sh (Antigravity CLI PreInvocation) — the two hooks differ in
# stdin/stdout shape but share this decision.

APP_SUPPORT="$HOME/Library/Application Support/OpenWhisperer"
# One file per dictation, named by the hash of its text (VoiceTurns in the app).
VOICE_TURNS="$APP_SUPPORT/voice_turns"
# The single file 2.1.1 and earlier wrote instead; read for one more release.
VOICE_TURN="$APP_SUPPORT/voice_turn"
# How long a dictation can be claimed (seconds) — kept uniform with the app and Pi.
FRESHNESS=900

# Response mode. Precedence: per-project OW_TTS_RESPONSE env → global file → "voice".
#   voice  (default) — speak only voice-dictated turns
#   always           — speak every turn
#   needed           — every turn is a candidate, but the model speaks only when the turn
#                      ends on the user (question / blocked / approval / failure). The gate
#                      lives in the nudge because this hook cannot see the turn's outcome,
#                      and the model takes it at the end of the turn, when it can.
resolve_mode() {
  local mode="$OW_TTS_RESPONSE"
  [ -z "$mode" ] && mode=$(cat "$APP_SUPPORT/tts_response_mode" 2>/dev/null | tr -d '[:space:]')
  [ -z "$mode" ] && mode="voice"
  printf '%s' "$mode"
}

# "Mute Spoken Replies" (menubar): while tts_muted exists, no turn is spoken, whatever the
# Response mode. Global on purpose — there is no per-project mute.
replies_muted() {
  [ -e "$APP_SUPPORT/tts_muted" ]
}

# Whether something answers on the port of the app's speak server (tts_port, else 8000). Costs a
# few milliseconds, and holds after a crash, which a file could not.
speak_server_answers() {
  local port=""
  { IFS= read -r port < "$APP_SUPPORT/tts_port"; } 2>/dev/null
  port="${port//[[:space:]]/}"
  case "$port" in ''|*[!0-9]*|??????*) port=8000 ;; esac
  [ "$port" -ge 1024 ] && [ "$port" -le 65535 ] || port=8000
  /usr/bin/nc -z -G 1 127.0.0.1 "$port" >/dev/null 2>&1
}

# Whether this turn's reply is to be spoken. $1 = mode, $2 = IS_VOICE (0/1). Call it AFTER
# match_and_claim_voice_turn: a dictated turn is claimed also when nothing is spoken, so unmuting
# later can't revive it. In the modes that speak typed turns the app may not be running, and the
# model must not be told to call a tool that isn't there.
reply_is_spoken() {
  replies_muted && return 1
  case "$1" in
    always|needed) speak_server_answers ;;   # needed: build_nudge makes the model decide
    *) [ "$2" -eq 1 ] ;;                     # voice (default); a stale "text" falls here
  esac
}

# Whether any dictation waits to be claimed. No process is started: this runs on every prompt.
voice_turn_pending() {
  local file
  for file in "$VOICE_TURN" "$VOICE_TURNS"/*; do
    [ -f "$file" ] && return 0
  done
  return 1
}

# Determine whether THIS turn was voice-dictated: a fresh signal whose hash matches the given
# prompt text. On a match, claim (consume) it so a later typed turn isn't also matched. Echoes
# "1" (matched and claimed) or "0". (Hashing MUST match VoiceSignal.canonicalHash.)
match_and_claim_voice_turn() {
  local text
  voice_turn_pending || { echo 0; return; }
  text=$(trim "$1")
  claim_voice_turn "$text" && { echo 1; return; }
  # Claude Code in an editor puts the open file or the selection in front of the prompt.
  case "$text" in
    "<ide_"*)
      text=$(trim "$(without_ide_blocks "$text")")
      [ -n "$text" ] && claim_voice_turn "$text" && { echo 1; return; } ;;
  esac
  echo 0
}

trim() { local s="$1"; s="${s#"${s%%[![:space:]]*}"}"; s="${s%"${s##*[![:space:]]}"}"; printf '%s' "$s"; }

# The prompt after its leading <ide_opened_file> and <ide_selection> blocks.
without_ide_blocks() {
  printf '%s' "$1" | jq -Rrsj '
    def after($tag):
      if startswith("<\($tag)>") and contains("</\($tag)>")
      then split("</\($tag)>")[1:] | join("</\($tag)>") else . end;
    def lstrip: until(startswith(" ") or startswith("\n") or startswith("\r") or startswith("\t") | not; .[1:]);
    def step: after("ide_opened_file") | after("ide_selection") | lstrip;
    step | until(. == step; step)' 2>/dev/null
}

# Claim the dictation of exactly this (trimmed) text. Of two hooks that see the same prompt only
# one succeeds, because only one can remove the file.
claim_voice_turn() {
  local hash file stored_hash stored_ts now
  if command -v shasum >/dev/null 2>&1; then
    hash=$(printf '%s' "$1" | shasum -a 256)
  else
    hash=$(printf '%s' "$1" | openssl dgst -sha256 -r)
  fi
  hash="${hash%% *}"
  case "$hash" in *[!0-9a-f]*) return 1 ;; esac
  [ "${#hash}" -eq 64 ] || return 1
  for file in "$VOICE_TURNS/$hash" "$VOICE_TURN"; do
    stored_hash="" stored_ts=""
    { IFS= read -r stored_hash; IFS= read -r stored_ts; } 2>/dev/null < "$file"
    [ "$stored_hash" = "$hash" ] || continue
    rm "$file" 2>/dev/null </dev/null || continue
    # Bash re-evaluates variable contents inside $(( )), so an array subscript in this field
    # would run command substitution: a signal holding `x[$(...)]` executes it. The files sit in
    # a 0700 dir and are app-written, so nothing crosses a privilege boundary — but this is the
    # documented cross-process IPC bus, which makes it an easy sink to forget.
    case "$stored_ts" in ''|*[!0-9]*) stored_ts=0 ;; esac
    now=$(date +%s)
    [ "$stored_ts" -gt 0 ] && [ "$((now - stored_ts))" -gt "$FRESHNESS" ] && continue
    return 0
  done
  return 1
}

# Spoken-summary length hint. Precedence: OW_TTS_STYLE env → tts_style file → legacy voice_detail.
resolve_length_phrase() {
  local style="$OW_TTS_STYLE"
  [ -z "$style" ] && style=$(cat "$APP_SUPPORT/tts_style" 2>/dev/null | tr -d '[:space:]')
  [ -z "$style" ] && style=$(cat "$APP_SUPPORT/voice_detail" 2>/dev/null | tr -d '[:space:]')
  case "$style" in
    terse) echo "one short, plain spoken sentence" ;;
    rich)  echo "a sentence or two of plain spoken summary" ;;
    # `full` used to fold into `rich`; since 2.0.0 it is its own, longest tier. Anyone
    # carrying the legacy value asked for maximum detail, so promoting them is a
    # restoration of that intent rather than a surprise.
    full)  echo "a spoken paragraph of four or five sentences" ;;
    *)     echo "one plain spoken sentence" ;;
  esac
}

# Depth nudge for the longest tier only. The base sentence asks for something that
# "summarizes your answer", which on its own would cap `full` at a longer summary —
# this tells the model to actually explain. Empty for every other tier.
resolve_depth_line() {
  local style="$OW_TTS_STYLE"
  [ -z "$style" ] && style=$(cat "$APP_SUPPORT/tts_style" 2>/dev/null | tr -d '[:space:]')
  [ -z "$style" ] && style=$(cat "$APP_SUPPORT/voice_detail" 2>/dev/null | tr -d '[:space:]')
  if [ "$style" = "full" ]; then
    echo " Use that paragraph to explain your reasoning and any trade-offs, not just the conclusion — but keep it spoken prose, with no lists, headings, code, or file paths."
  else
    echo ""
  fi
}

# Native-tongue flavor: for a personified voice, an ungated persona: a light national
# character, set for English too. The flavors stay subdued, so they don't detract from the
# message. Personality only, no vocabulary steering; whatever code-switching happens is the
# model's own.
# This map is the source of truth for what the model is told (unknown voice → nothing).
# `VoicePersona` in OpenWhispererKit mirrors it for display only, so Settings can disclose the
# persona a voice carries; reword here first. HookTests' voicePersonaParityFailures() parses
# these arms and fails if the two drift.

# The voice a reply is spoken in: per-project OW_TTS_VOICE env → global tts_voice file → Heart,
# the app's default. A repository's value goes into the instruction the model gets, so it counts
# only when it looks like a voice id; anything else in it would be read by the model as text.
resolve_voice() {
  local voice="${OW_TTS_VOICE//[[:space:]]/}"
  if [ "${#voice}" -gt 32 ] || [ -n "$(printf '%s' "$voice" | LC_ALL=C tr -d 'A-Za-z0-9_:')" ]; then voice=""; fi
  if [ -z "$voice" ]; then
    { IFS= read -r voice < "$APP_SUPPORT/tts_voice"; } 2>/dev/null
    voice="${voice//[[:space:]]/}"
  fi
  printf '%s' "${voice:-pocket:heart}"
}

# The Pocket TTS voice a voice id is spoken in. Owner, 3 Nov 2026: Pocket TTS is the only engine;
# Kokoro and Supertonic-3 were removed and nothing replaces them. The app moves a stored
# tts_voice to Pocket once at launch, but a per-project OW_TTS_VOICE can still name an old voice,
# and the app speaks it in the closest Pocket voice — so the persona and the reply language must
# be read from that voice, not from the old id:
#   - a Supertonic-3 id in one of Pocket's six other languages, or Kokoro's Spanish, French,
#     Italian or Portuguese voice → jane in that language (`supertonic:de:M1` → pocket:de:jane);
#   - any other old voice by its sex → Heart (female) or Michael (male): Kokoro's second letter
#     (`bm_george`), Supertonic's style (`M1`; none was F1);
#   - `pocket:en:<name>` → pocket:<name> (English is the plain form);
#   - anything else as given (lowercased): a Pocket id, or no voice the app knows.
# Mirrors VoiceMigration.pocketID(forLegacy:) in the app and pocketVoice() in the Pi extension;
# HookTests' voiceIDParityFailures() runs all three over the same ids.
pocket_voice() {
  local id lang style rest
  id=$(printf '%s' "$1" | tr -d '[:space:]' | tr '[:upper:]' '[:lower:]')
  case "$id" in
    pocket:en:*) printf 'pocket:%s' "${id#pocket:en:}"; return ;;
    supertonic:*)
      lang=$(printf '%s' "$id" | cut -d: -f2)
      style=$(printf '%s' "$id" | cut -d: -f3)
      case "$lang" in
        es|it|pt|nl|de|fr) printf 'pocket:%s:jane' "$lang" ;;
        [a-z][a-z]) case "$style" in m*) printf 'pocket:michael' ;; *) printf 'pocket:heart' ;; esac ;;
        *) printf '%s' "$id" ;;
      esac
      return ;;
  esac
  # Kokoro's id shape: two letters (language, then f or m), an underscore, then letters, digits
  # or underscores (af_heart, zm_yunxi).
  rest="${id:3}"
  case "$id" in
    [a-z][a-z]_?*)
      case "$rest" in *[!a-z0-9_]*) printf '%s' "$id"; return ;; esac
      case "${id:0:1}" in
        e) printf 'pocket:es:jane' ;;
        f) printf 'pocket:fr:jane' ;;
        i) printf 'pocket:it:jane' ;;
        p) printf 'pocket:pt:jane' ;;
        *) case "${id:1:1}" in m) printf 'pocket:michael' ;; *) printf 'pocket:heart' ;; esac ;;
      esac
      return ;;
  esac
  printf '%s' "$id"
}

# The key resolve_flavor() looks a voice's persona up by: its speaker's documented accent. heart
# is af_heart's clone; jane, eve and michael are American VCTK speakers (p339, p361, p360), vera
# an English one (p229); alba's accent is not documented, so she gets none, and jane in the six
# other languages gets none either (the reply-language line takes its place). An old Kokoro or
# Supertonic-3 id gets the persona of the Pocket voice that now speaks it (pocket_voice), and
# anything else none. (Before 3 Nov 2026 a Kokoro id was keyed by its first character —
# `bf_emma` → b, British — but Heart, who now says it, is American.) Mirrors PocketVoice.personaKey
# (Kit) and POCKET_PERSONA_KEYS (Pi); HookTests parses these arms, so keep their shape:
# pocket:<name>) echo "<key>".
voice_persona_key() {
  case "$(pocket_voice "$1")" in
    pocket:heart) echo "a" ;;
    pocket:jane) echo "a" ;;
    pocket:eve) echo "a" ;;
    pocket:michael) echo "a" ;;
    pocket:vera) echo "b" ;;
    pocket:*) echo "" ;;
    *) echo "" ;;
  esac
}

resolve_flavor() {
  local voice
  voice=$(resolve_voice)

  # Explicit persona wins over the voice's own. Per-project OW_TTS_PERSONA env → global
  # tts_persona file → "auto" (follow the voice), which is also what an absent file means.
  local override="$OW_TTS_PERSONA"
  [ -z "$override" ] && override=$(cat "$APP_SUPPORT/tts_persona" 2>/dev/null)
  override=$(printf '%s' "$override" | tr -d '[:space:]' | tr 'A-Z' 'a-z')

  # One case, two kinds of key: a single character for the automatic path (voice_persona_key
  # gives `a` or `b`; the other seven are what Kokoro's first character used to select, kept so
  # the Kit's VoicePersona.prefix and Pi stay one map), and the persona id for an override.
  # Single chars and words cannot collide, so they share arms.
  # Try the override first, then the voice's own key. One `case`, walked at most twice,
  # so an unrecognized override degrades to the voice instead of stripping the persona —
  # and there is no second copy of the map to drift out of sync with this one.
  local auto
  auto=$(voice_persona_key "$(printf '%s' "$voice" | tr 'A-Z' 'a-z')")
  local primary="$auto" chose_override=0
  [ -n "$override" ] && [ "$override" != "auto" ] && primary="$override" && chose_override=1

  local accent="" persona="" desc="" key
  for key in "$primary" "$auto"; do
  case "$key" in
    a|american)  accent="American English";     persona="American";  desc="quietly self-assured, with a light touch of Silicon Valley hype" ;;
    b|british)   accent="British English";      persona="British";   desc="dry and unflappable, with a streak of deadpan wit and gentle irony" ;;
    f|french)    accent="French";               persona="French";    desc="dry and faintly unimpressed, given to the occasional philosophical shrug" ;;
    i|italian)   accent="Italian";              persona="Italian";   desc="warm and expressive; things are either wonderful or a small catastrophe, rarely in between" ;;
    e|spanish)   accent="Spanish";              persona="Spanish";   desc="relaxed and direct; there's always time, and it'll all be fine" ;;
    p|brazilian) accent="Brazilian Portuguese"; persona="Brazilian"; desc="sunny and easygoing, unbothered, always a friendly way around things" ;;
    h|hindi)     accent="Hindi";                persona="Hindi";     desc="warm and irrepressibly helpful, the eternal problem-solver, assuring you it's no trouble at all" ;;
    j|japanese)  accent="Japanese";             persona="Japanese";  desc="courteous and understated, meticulous, softening things, quietly prizing care and subtlety" ;;
    z|chinese)   accent="Mandarin Chinese";     persona="Chinese";   desc="pragmatic and modest, understated, fond of a proverb, unfussed by small things" ;;
    dutch)       accent="Dutch";                persona="Dutch";     desc="direct to the point of bluntness and considers that a courtesy; says the plain thing and trusts you can take it" ;;
    german)      accent="German";               persona="German";    desc="precise and thorough, quietly certain there is a correct way; jokes arrive deadpan and structurally sound" ;;
    polish)      accent="Polish";               persona="Polish";    desc="warm underneath a matter-of-fact surface; expects the worst, copes admirably, mentions neither" ;;
    russian)     accent="Russian";              persona="Russian";   desc="sombre and unhurried, fond of a bleak aphorism, unimpressed by enthusiasm" ;;
    turkish)     accent="Turkish";              persona="Turkish";   desc="hospitable and generous with reassurance; takes personal responsibility for your comfort" ;;
    finnish)     accent="Finnish";              persona="Finnish";   desc="sparing with words, comfortable with silence; says the necessary thing and stops" ;;
    korean)      accent="Korean";               persona="Korean";    desc="brisk and thorough, quietly competitive about doing it properly" ;;
    greek)       accent="Greek";                persona="Greek";     desc="expansive and quick to debate, always warmly; takes the long view, having watched empires come and go" ;;
  esac
    # Matched on the first pass? Then the override (if any) stuck. Matched only on the
    # second? The override was unrecognized, so this is really the automatic path.
    if [ -n "$persona" ]; then break; fi
    chose_override=0
  done

  if [ -z "$persona" ]; then
    echo ""
  elif [ "$chose_override" -eq 1 ]; then
    # Overridden: say nothing about the accent. It comes from the voice, not this persona,
    # and naming the persona's own accent here would describe a voice that isn't speaking.
    # Keeps the "voice speaking your reply" sentinel HookTests keys on.
    echo " Adopt $(article "$persona") ${persona} persona for the voice speaking your reply: ${desc}."
  else
    echo " The voice speaking your reply has $(article "$accent") ${accent} accent. Adopt $(article "$persona") ${persona} persona: ${desc}."
  fi
}

# "a" or "an" for the word that follows: "an American English accent", "a British persona".
# Initial letter only — none of the names above start with a silent h or a "you" sound.
article() {
  case "$1" in
    [AEIOUaeiou]*) echo "an" ;;
    *) echo "a" ;;
  esac
}


# Reply language for the six-language voices: jane in Spanish, Italian, Portuguese, Dutch, German
# and French. When one of those voices is active, its language is the *default* language of the
# text passed to `speak`; the model may switch (see below). The language rides inside the voice
# id (`pocket:<lang>:jane`), so this is a plain code→name lookup.
#
# This map steers the model, so it is the source of truth, but it has two mirrors: the group
# names in TTSVoiceRegistry (Kit) and Pi's LANGUAGES map. HookTests holds all three equal
# (voiceLanguageParityFailures, piNudgeParityFailures): change them together.
# The English voices are unaffected; `en` gets no line since English is the default.
# Owner, 3 Nov 2026 (Pocket TTS only): the map holds exactly the seven languages Pocket speaks. A
# language Pocket has no model for gets no voice, so it gets no line either — not from an old
# Supertonic-3 id (Heart or Michael speaks that now) and not from a pin (it is ignored).
resolve_language_line() {
  # The reply language has two layers. A *pin* — per-project OW_TTS_LANGUAGE, else the global
  # tts_language file — names the language every spoken reply is written in, whatever the
  # conversation is in. Without a pin, a six-language voice's own language is only the
  # *default*: the model may switch when asked or when the conversation is in another language,
  # because the engine follows the language of the text it is handed (TTSLanguageFollow in the
  # app) among Pocket's seven, not the language fused into the voice id. The English voices get
  # no line at all.
  local pin="$OW_TTS_LANGUAGE"
  [ -z "$pin" ] && pin=$(cat "$APP_SUPPORT/tts_language" 2>/dev/null)
  # Normalize the pin: whitespace, case, and a BCP-47 region/script subtag (`pt-BR`, `pt_BR`
  # → `pt`). `english` stays accepted — the first cut of OW_TTS_LANGUAGE took it, and a
  # hand-written tts_language file may still say so. Codes are the contract otherwise.
  pin=$(printf '%s' "$pin" | tr -d '[:space:]' | tr '[:upper:]' '[:lower:]' | cut -d- -f1 | cut -d_ -f1)
  [ "$pin" = "english" ] && pin="en"

  local voice
  # The voice the app speaks it in (an old Kokoro or Supertonic-3 id mapped), then its language.
  voice=$(pocket_voice "$(resolve_voice)")
  local vcode=""
  case "$voice" in
    pocket:??:jane) vcode=$(printf '%s' "$voice" | cut -d: -f2) ;;
  esac

  # One code → name map, consulted for the pin first and the voice second. Keep the arms in
  # their current shape (code, close-paren, language=name): HookTests parses them for parity
  # with TTSVoiceRegistry's group names and the Pi extension's LANGUAGES map.
  local kind code language
  for kind in pin voice; do
    if [ "$kind" = "pin" ]; then code="$pin"; else code="$vcode"; fi
    [ -z "$code" ] && continue
    language=""
    case "$code" in
      en) language="English" ;;
      es) language="Spanish" ;;    it) language="Italian" ;;     pt) language="Portuguese" ;;
      nl) language="Dutch" ;;      de) language="German" ;;      fr) language="French" ;;
    esac
    [ -z "$language" ] && continue
    # Sentinel phrase "Write the text you pass to `speak` in" is kept distinct from
    # resolve_flavor's "voice speaking your reply" so the two layers stay independently
    # assertable in HookTests.
    if [ "$kind" = "pin" ]; then
      echo " Write the text you pass to \`speak\` in ${language}, whatever language the conversation is in. Your on-screen reply stays in the language of the conversation."
      return
    fi
    [ "$code" = "en" ] && { echo ""; return; }
    echo " Write the text you pass to \`speak\` in ${language} by default — that is the selected voice's language — but switch to whatever language I ask for or the conversation is in; the voice follows the language you write. Your on-screen reply stays in the language of the conversation."
    return
  done
  echo ""
}

# Speak tool args → tell the model the exact voice to pass to `speak` to prevent guesswork.
# We always explicitly instruct the model to pass the active voice (global or overridden). An old
# Kokoro or Supertonic-3 id is passed as it is: the app speaks it in the closest Pocket voice and
# logs that once. No speed since 3 Nov 2026: Pocket TTS has none, so OW_TTS_SPEED is not read and
# the `speak` tool no longer offers one.
resolve_speak_args() {
  local ovr
  ovr=" voice=\"$(resolve_voice)\""
  # Conditional wording in "needed" mode: an unconditional "Call it with…" directly after
  # "do NOT call the tool at all" reads as a contradictory imperative.
  if [ "$(resolve_mode)" = "needed" ]; then
    echo " If you do speak, call it with${ovr}."
  else
    echo " Call it with${ovr}."
  fi
}

# Build the full nudge sentence. $1 = IS_VOICE (0/1).
build_nudge() {
  local is_voice="$1"
  local mode len flavor speak_args lang_line depth_line prefix core
  mode=$(resolve_mode)
  len=$(resolve_length_phrase)
  flavor=$(resolve_flavor)
  speak_args=$(resolve_speak_args)
  lang_line=$(resolve_language_line)
  depth_line=$(resolve_depth_line)

  if [ "$mode" = "needed" ]; then
    # "Only when I'm needed" cannot be decided here: this hook runs at prompt-submit, before the
    # turn exists, and there is deliberately no Stop hook. Nor can the model decide it at the
    # start of the turn, before it knows that it will be blocked or fail. So the gate is
    # delegated to the model, at its closing message. Same accepted trade as the rest of the
    # handshake — no fallback either way.
    prefix="Speak this reply ONLY if it needs something from me."
    core=$(printf 'Do the work as usual. When you are about to write your closing message, or to stop and ask me something, decide whether the turn ends on me: you are asking a question, you are blocked, you need my approval for something risky or destructive, or something failed and I have to choose what happens next. If it does, call the `speak` tool exactly once before you write that message, passing %s that says plainly what you need from me and stands alone when heard.%s If the work simply succeeded and needs nothing from me, do NOT call the tool at all — staying silent is the correct outcome, and a spoken "all done" is exactly what this mode exists to avoid.' \
      "$len" "$depth_line")
  else
    if [ "$is_voice" -eq 1 ]; then
      prefix="This turn was dictated by voice."
    else
      prefix="This reply should be spoken aloud."
    fi
    core=$(printf 'Before writing your on-screen reply, your FIRST action must be to call the `speak` tool exactly once, passing %s that summarizes your answer and stands alone when heard.%s Do not skip the speak call.' \
      "$len" "$depth_line")
  fi

  printf '%s %s%s Then write your full reply on screen as usual. Do not mention the tool in your written reply.%s%s' \
    "$prefix" "$core" "$speak_args" "$flavor" "$lang_line"
}
