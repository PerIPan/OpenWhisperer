/**
 * OpenWhisperer voice extension for Pi.
 *
 * Brings OpenWhisperer's voice mode to the Pi coding agent, which has no MCP:
 *   1. Registers a `speak` tool that plays text via OpenWhisperer's local TTS server (:8000).
 *   2. On a voice-dictated turn (the prompt's hash is one of the app's `voice_turns`), injects a
 *      hidden per-turn nudge so the model calls `speak` first with a standalone spoken summary.
 *   3. Carries the same persona and reply-language layers as the bash hook: the two maps below
 *      mirror `resolve_flavor()` and `resolve_language_line()` in hooks/voice-shared.sh.
 *
 * Mirrors hooks/voice-context.sh + voice-shared.sh (gating, nudge, persona, language) and the
 * speak MCP tool (in-app playback). Single self-contained file — no MCP server, no bash hook —
 * which is why the maps are copied rather than sourced. The hook stays the source of truth:
 * reword there first. HookTests' piNudgeParityFailures() parses both files and fails on drift.
 */
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { Type } from "typebox";
import { Text } from "@earendil-works/pi-tui";
import { createHash } from "node:crypto";
import { appendFileSync, existsSync, readFileSync, rmSync } from "node:fs";
import { connect } from "node:net";
import { homedir } from "node:os";
import { join } from "node:path";

const APP_SUPPORT = join(homedir(), "Library", "Application Support", "OpenWhisperer");
// One file per dictation, named by the hash of its text; and the single file 2.1.1 and earlier
// wrote instead, read for one more release. Mirrors hooks/voice-shared.sh.
const VOICE_TURNS = join(APP_SUPPORT, "voice_turns");
const VOICE_TURN = join(APP_SUPPORT, "voice_turn");
// "Mute Spoken Replies" (menubar). Mirrors replies_muted() in hooks/voice-shared.sh.
const TTS_MUTED = join(APP_SUPPORT, "tts_muted");
const MUTED_MESSAGE =
  "Not spoken: the user has muted spoken replies in OpenWhisperer. Do not retry; reply in text only.";
// The port the app's TTS server last bound (Settings → Advanced), else 8000. Read per call, so a
// port change reaches Pi without a /reload. Same 1024–65535 range as the app's TTSPort.
function ttsPort(): number {
  try {
    const n = Number.parseInt(readFileSync(join(APP_SUPPORT, "tts_port"), "utf8").trim(), 10);
    if (Number.isInteger(n) && n >= 1024 && n <= 65535) return n;
  } catch {}
  return 8000;
}

/** Whether something answers on that port. Mirrors speak_server_answers() in voice-shared.sh. */
function speakServerAnswers(): Promise<boolean> {
  return new Promise((resolve) => {
    const socket = connect({ host: "127.0.0.1", port: ttsPort(), timeout: 1000 });
    const done = (answers: boolean) => {
      socket.destroy();
      resolve(answers);
    };
    socket.once("connect", () => done(true));
    socket.once("timeout", () => done(false));
    socket.once("error", () => done(false));
  });
}

const FRESHNESS_S = 900; // how long a dictation can be claimed — matches voice-shared.sh

function readPref(envVar: string, file: string, fallback: string): string {
  const env = process.env[envVar]?.trim();
  if (env) return env;
  try {
    return readFileSync(join(APP_SUPPORT, file), "utf8").trim() || fallback;
  } catch {
    return fallback;
  }
}

/**
 * The voice a reply is spoken in — mirrors `resolve_voice()` in hooks/voice-shared.sh:
 * OW_TTS_VOICE env → tts_voice file → Heart, the app's default. A repository's value counts only
 * when it looks like a voice id.
 */
function resolveVoice(): string {
  const project = (process.env.OW_TTS_VOICE ?? "").replace(/\s+/g, "");
  if (/^[A-Za-z0-9_:]{1,32}$/.test(project)) return project;
  try {
    const chosen = readFileSync(join(APP_SUPPORT, "tts_voice"), "utf8").split("\n")[0].replace(/\s+/g, "");
    if (chosen) return chosen;
  } catch {}
  return "pocket:heart";
}

function nudgeLen(style: string): string {
  switch (style) {
    case "terse":
      return "one short, plain spoken sentence";
    case "rich":
      return "a sentence or two of plain spoken summary";
    case "full":
      return "a spoken paragraph of four or five sentences";
    default:
      return "one plain spoken sentence";
  }
}

/// Extra instruction for the longest tier only — mirrors `resolve_depth_line` in
/// hooks/voice-shared.sh. Without it, "full" reads as just a longer summary.
function nudgeDepth(style: string): string {
  if (style !== "full") return "";
  return (
    " Use that paragraph to explain your reasoning and any trade-offs, not just the conclusion" +
    " — but keep it spoken prose, with no lists, headings, code, or file paths."
  );
}

/**
 * Native-tongue flavor — mirrors `resolve_flavor()` in hooks/voice-shared.sh. One table, two
 * kinds of key: a single character for the automatic path (`personaKey()` gives "a" or "b"; the
 * other seven are what Kokoro's first character used to select, kept so the three copies stay one
 * map), and the persona id for an override (OW_TTS_PERSONA env → tts_persona file → "auto" =
 * follow the voice). Single chars and words cannot collide, so they share entries. Personality
 * only, no vocabulary steering, kept subdued.
 */
const PERSONAS: Array<{ keys: string[]; accent: string; persona: string; desc: string }> = [
  { keys: ["a", "american"], accent: "American English", persona: "American", desc: "quietly self-assured, with a light touch of Silicon Valley hype" },
  { keys: ["b", "british"], accent: "British English", persona: "British", desc: "dry and unflappable, with a streak of deadpan wit and gentle irony" },
  { keys: ["f", "french"], accent: "French", persona: "French", desc: "dry and faintly unimpressed, given to the occasional philosophical shrug" },
  { keys: ["i", "italian"], accent: "Italian", persona: "Italian", desc: "warm and expressive; things are either wonderful or a small catastrophe, rarely in between" },
  { keys: ["e", "spanish"], accent: "Spanish", persona: "Spanish", desc: "relaxed and direct; there's always time, and it'll all be fine" },
  { keys: ["p", "brazilian"], accent: "Brazilian Portuguese", persona: "Brazilian", desc: "sunny and easygoing, unbothered, always a friendly way around things" },
  { keys: ["h", "hindi"], accent: "Hindi", persona: "Hindi", desc: "warm and irrepressibly helpful, the eternal problem-solver, assuring you it's no trouble at all" },
  { keys: ["j", "japanese"], accent: "Japanese", persona: "Japanese", desc: "courteous and understated, meticulous, softening things, quietly prizing care and subtlety" },
  { keys: ["z", "chinese"], accent: "Mandarin Chinese", persona: "Chinese", desc: "pragmatic and modest, understated, fond of a proverb, unfussed by small things" },
  { keys: ["dutch"], accent: "Dutch", persona: "Dutch", desc: "direct to the point of bluntness and considers that a courtesy; says the plain thing and trusts you can take it" },
  { keys: ["german"], accent: "German", persona: "German", desc: "precise and thorough, quietly certain there is a correct way; jokes arrive deadpan and structurally sound" },
  { keys: ["polish"], accent: "Polish", persona: "Polish", desc: "warm underneath a matter-of-fact surface; expects the worst, copes admirably, mentions neither" },
  { keys: ["russian"], accent: "Russian", persona: "Russian", desc: "sombre and unhurried, fond of a bleak aphorism, unimpressed by enthusiasm" },
  { keys: ["turkish"], accent: "Turkish", persona: "Turkish", desc: "hospitable and generous with reassurance; takes personal responsibility for your comfort" },
  { keys: ["finnish"], accent: "Finnish", persona: "Finnish", desc: "sparing with words, comfortable with silence; says the necessary thing and stops" },
  { keys: ["korean"], accent: "Korean", persona: "Korean", desc: "brisk and thorough, quietly competitive about doing it properly" },
  { keys: ["greek"], accent: "Greek", persona: "Greek", desc: "expansive and quick to debate, always warmly; takes the long view, having watched empires come and go" },
];

/**
 * The Pocket TTS voice a voice id is spoken in — mirrors `pocket_voice()` in hooks/voice-shared.sh
 * and the app's VoiceMigration.pocketID(forLegacy:). Owner, 3 Nov 2026: Pocket TTS is the only
 * engine; Kokoro and Supertonic-3 were removed and nothing replaces them. A per-project
 * OW_TTS_VOICE can still name an old voice, which the app speaks in the closest Pocket voice: one
 * in Pocket's six other languages → jane in that language (Supertonic `de`, Kokoro `e/f/i/p`),
 * any other by its sex → Heart or Michael. `pocket:en:<name>` is `pocket:<name>`; anything else
 * as given. HookTests' voiceIDParityFailures() runs this file in node against the hook.
 */
const SIX_LANGUAGES = ["es", "it", "pt", "nl", "de", "fr"];
const KOKORO_LANGUAGES: Record<string, string> = { e: "es", f: "fr", i: "it", p: "pt" };
function pocketVoice(raw: string): string {
  const id = raw.replace(/\s+/g, "").toLowerCase();
  if (id.startsWith("pocket:en:")) return `pocket:${id.slice("pocket:en:".length)}`;
  if (id.startsWith("supertonic:")) {
    const [lang = "", style = ""] = id.slice("supertonic:".length).split(":");
    if (SIX_LANGUAGES.includes(lang)) return `pocket:${lang}:jane`;
    if (!/^[a-z]{2}$/.test(lang)) return id;
    return style.startsWith("m") ? "pocket:michael" : "pocket:heart";
  }
  if (/^[a-z]{2}_[a-z0-9_]+$/.test(id)) {
    const lang = KOKORO_LANGUAGES[id.charAt(0)];
    if (lang) return `pocket:${lang}:jane`;
    return id.charAt(1) === "m" ? "pocket:michael" : "pocket:heart";
  }
  return id;
}

/**
 * The persona key of a voice — mirrors `voice_persona_key()` in hooks/voice-shared.sh: the
 * speaker's documented accent of the Pocket voice that says it (`pocket:` starts with p, the
 * Brazilian key, so a first-character rule would turn every one Brazilian); alba's accent is
 * undocumented and jane in the six other languages gets a reply-language line instead, so none.
 * HookTests holds this map equal to the hook's and the Kit's.
 */
const POCKET_PERSONA_KEYS: Record<string, string> = { heart: "a", jane: "a", eve: "a", michael: "a", vera: "b" };
function personaKey(voice: string): string {
  const v = pocketVoice(voice);
  if (v.startsWith("pocket:")) return POCKET_PERSONA_KEYS[v.slice("pocket:".length)] ?? "";
  return "";
}

/**
 * The persona line for the active voice, or "" for a voice without one. An explicit persona wins
 * over the voice's own; the override is tried first and the voice's prefix second, so an
 * unrecognized override degrades to the voice instead of stripping the persona.
 */
function resolveFlavor(): string {
  const voice = resolveVoice();
  const override = readPref("OW_TTS_PERSONA", "tts_persona", "").replace(/\s+/g, "").toLowerCase();
  const prefix = personaKey(voice);
  let choseOverride = Boolean(override) && override !== "auto";
  for (const key of [choseOverride ? override : prefix, prefix]) {
    const hit = key ? PERSONAS.find((p) => p.keys.includes(key)) : undefined;
    if (hit) {
      // Overridden: say nothing about the accent. It comes from the voice, not this persona,
      // and naming the persona's own accent would describe a voice that isn't speaking.
      return choseOverride
        ? ` Adopt ${article(hit.persona)} ${hit.persona} persona for the voice speaking your reply: ${hit.desc}.`
        : ` The voice speaking your reply has ${article(hit.accent)} ${hit.accent} accent. Adopt ${article(hit.persona)} ${hit.persona} persona: ${hit.desc}.`;
    }
    choseOverride = false;
  }
  return "";
}

/** "a" or "an" for the word that follows — mirrors `article()` in voice-shared.sh. */
function article(word: string): string {
  return /^[aeiou]/i.test(word) ? "an" : "a";
}

/**
 * Reply language — mirrors `resolve_language_line()` in hooks/voice-shared.sh, including the
 * `en` entry. A *pin* (`OW_TTS_LANGUAGE`, else the `tts_language` file) names the language
 * every spoken reply is written in. Without one, a six-language voice's own language (jane in
 * Spanish, Italian, Portuguese, Dutch, German or French) is only the default: the engine follows
 * the language of the text among Pocket's seven (TTSLanguageFollow), so the model may switch when
 * asked. The English voices get nothing. Exactly the seven languages Pocket TTS speaks (owner,
 * 3 Nov 2026): a language with no Pocket model gets no line, from a pin or an old voice id.
 */
const LANGUAGES: Record<string, string> = {
  en: "English",
  es: "Spanish", it: "Italian", pt: "Portuguese", nl: "Dutch", de: "German", fr: "French",
};

function resolveLanguageLine(): string {
  // Same normalization as the hook: whitespace, case, a BCP-47 subtag (`pt-BR` → `pt`), and
  // the `english` alias the first cut of OW_TTS_LANGUAGE accepted.
  let pin = readPref("OW_TTS_LANGUAGE", "tts_language", "").replace(/\s+/g, "").toLowerCase().split(/[-_]/)[0];
  if (pin === "english") pin = "en";
  const pinned = LANGUAGES[pin];
  // Sentinel phrase kept distinct from resolveFlavor's "voice speaking your reply" so the two
  // layers stay independently assertable.
  if (pinned) {
    return (
      ` Write the text you pass to \`openwhisperer_speak\` in ${pinned}, whatever language the` +
      ` conversation is in. Your on-screen reply stays in the language of the conversation.`
    );
  }
  // The voice the app speaks it in (an old Kokoro or Supertonic-3 id mapped), then its language.
  const voice = pocketVoice(resolveVoice());
  const code = /^pocket:..:jane$/.test(voice) ? voice.split(":")[1] : "";
  if (!code || code === "en") return "";
  const language = LANGUAGES[code];
  if (!language) return "";
  return (
    ` Write the text you pass to \`openwhisperer_speak\` in ${language} by default — that is the` +
    ` selected voice's language — but switch to whatever language I ask for or the conversation` +
    ` is in; the voice follows the language you write. Your on-screen reply stays in the language` +
    ` of the conversation.`
  );
}

function debug(msg: string): void {
  if (!process.env.OW_PI_DEBUG) return;
  try {
    appendFileSync(join(APP_SUPPORT, "pi-voice.log"), `${new Date().toISOString()} ${msg}\n`);
  } catch {
    /* ignore */
  }
}

/**
 * Whether `prompt` was dictated: one of the app's signals holds its hash and is fresh. The signal
 * is removed, so a later typed turn isn't matched too; of two readers only one can remove it.
 * The hash must match VoiceSignal.canonicalHash: sha256 of the whitespace-trimmed text.
 */
function claimVoiceTurn(prompt: string): boolean {
  const hash = createHash("sha256").update(prompt.trim()).digest("hex");
  for (const file of [join(VOICE_TURNS, hash), VOICE_TURN]) {
    let lines: string[];
    try {
      lines = readFileSync(file, "utf8").split("\n");
      if (lines[0].trim() !== hash) continue;
      rmSync(file);
    } catch {
      continue;
    }
    const written = Number.parseInt((lines[1] ?? "").trim(), 10);
    if (Number.isFinite(written) && Math.floor(Date.now() / 1000) - written > FRESHNESS_S) continue;
    return true;
  }
  return false;
}

export default function (pi: ExtensionAPI) {
  // 1. The `speak` tool — plays text aloud via OpenWhisperer's local TTS (fire-and-forget).
  pi.registerTool({
    name: "openwhisperer_speak",
    label: "OpenWhisperer",
    description:
      "Speak the given text aloud through OpenWhisperer's local voice (text-to-speech). " +
      "Fire-and-forget: returns immediately while audio plays.",
    promptSnippet: "Speak a short spoken summary aloud via OpenWhisperer TTS",
    parameters: Type.Object({
      text: Type.String({ description: "The text to speak aloud." }),
    }),
    async execute(_toolCallId, params) {
      debug(`speak tool called: ${JSON.stringify(params.text).slice(0, 80)}`);
      // Per-project voice: read here (the extension owns the call, so this is deterministic —
      // no dependency on the model echoing args). An old Kokoro or Supertonic-3 id goes as it is;
      // the app speaks it in the closest Pocket voice. No speed since 3 Nov 2026: Pocket TTS has
      // none, so OW_TTS_SPEED / tts_speed are not read.
      const voice = resolveVoice();
      // Muted (menubar): say so instead of "Speaking." — same text as the MCP speak tool's
      // MCPServer.mutedMessage (HookTests holds them equal).
      if (existsSync(TTS_MUTED)) {
        return { content: [{ type: "text", text: MUTED_MESSAGE }] };
      }
      const body = { input: params.text, voice };
      let reply: { status?: unknown; message?: unknown } = {};
      const url = `http://localhost:${ttsPort()}/v1/audio/play`;
      try {
        const res = await fetch(url, {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify(body),
        });
        // The app answers only 200 or 202. Anything else is not OpenWhisperer playing it: another
        // program on the port (OpenWhisperer could not bind it), or a path it does not serve.
        if (!res.ok) {
          const text =
            `speak failed: ${url} answered HTTP ${res.status}. Nothing was spoken. ` +
            "Do not retry; reply in text only.";
          return { content: [{ type: "text", text }], isError: true };
        }
        try {
          reply = (await res.json()) as typeof reply;
        } catch {
          /* no JSON body: an older app; it played */
        }
      } catch (e) {
        return {
          // Same instruction as the HTTP failure above: nothing is listening, so a retry
          // would fail the same way.
          content: [{
            type: "text",
            text: `speak failed: ${(e as Error).message}. Nothing was spoken. Do not retry; reply in text only.`,
          }],
          isError: true,
        };
      }
      // Not spoken (the voice's model still downloading or failed, or a language Pocket TTS has
      // no voice for): the app says why, in the muted message's shape — pass it on rather than
      // claim "Speaking." Same text the MCP speak tool returns (PocketReadiness, in the app).
      if (reply.status === "not_spoken" && typeof reply.message === "string") {
        return { content: [{ type: "text", text: reply.message }] };
      }
      return { content: [{ type: "text", text: "Speaking." }] };
    },
    // Pretty TUI header: show the brand, not the snake_case wire name (openwhisperer_speak).
    renderCall(_args, theme) {
      return new Text(theme.fg("toolTitle", theme.bold("OpenWhisperer")), 0, 0);
    },
  });

  // 2. The gated nudge — on a turn the response mode means to speak, inject a hidden directive
  //    telling the model to call `speak` first. Per-turn, invisible to the on-screen reply.
  pi.on("before_agent_start", async (event) => {
    const prompt = typeof event.prompt === "string" ? event.prompt : "";
    if (!prompt) return;

    const mode = readPref("OW_TTS_RESPONSE", "tts_response_mode", "voice");
    const isVoice = claimVoiceTurn(prompt);

    // Response mode: "always" speaks every turn; "needed" makes every turn a candidate but
    // hands the decision to the model; "voice" (default, and any stale "text") speaks only
    // dictated turns. Mirrors the mode table in hooks/voice-shared.sh.
    // Muted wins over every mode; isVoice was computed (and the dictation claimed) first. In the
    // modes that speak typed turns the app may not be running: then there is no tool to call.
    const muted = existsSync(TTS_MUTED);
    const speak = !muted && (mode === "always" || mode === "needed" ? await speakServerAnswers() : isVoice);

    debug(`before_agent_start mode=${mode} isVoice=${isVoice} muted=${muted} speak=${speak}`);
    if (!speak) return;

    const style = readPref("OW_TTS_STYLE", "tts_style", "normal");
    const len = nudgeLen(style);
    const depth = nudgeDepth(style);
    // Persona and reply-language layers ride after the tail, in the same order build_nudge()
    // appends them in hooks/voice-shared.sh (no speak-args line: the tool reads the voice itself).
    const tail =
      ` Then write your full reply on screen as usual. Do not mention the tool in your written reply.` +
      resolveFlavor() +
      resolveLanguageLine();

    // "Only when I'm needed" cannot be decided here — this runs before the turn exists — so
    // the gate is delegated to the model at its closing message, in the words of build_nudge()
    // in hooks/voice-shared.sh (HookTests holds the two equal).
    const nudge =
      mode === "needed"
        ? `Speak this reply ONLY if it needs something from me. Do the work as usual. When you are about ` +
          `to write your closing message, or to stop and ask me something, decide whether the turn ends on ` +
          `me: you are asking a question, you are blocked, you need my approval for something risky or ` +
          `destructive, or something failed and I have to choose what happens next. If it does, call the ` +
          `\`openwhisperer_speak\` tool exactly once before you write that message, passing ${len} that says ` +
          `plainly what you need from me and stands alone when heard.${depth} If the work simply succeeded ` +
          `and needs nothing from me, do NOT call the tool at all — staying silent is the correct outcome, ` +
          `and a spoken "all done" is exactly what this mode exists to avoid.${tail}`
        : `${isVoice ? "This turn was dictated by voice. " : ""}Before writing your on-screen reply, your ` +
          `FIRST action must be to call the \`openwhisperer_speak\` tool exactly once, passing ${len} that ` +
          `summarizes your answer and stands alone when heard.${depth} Do not skip the speak call.${tail}`;

    return {
      message: {
        customType: "openwhisperer-voice-nudge",
        content: nudge,
        display: false,
      },
    };
  });
}
