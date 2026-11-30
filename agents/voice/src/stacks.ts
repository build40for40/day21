import Anthropic from "@anthropic-ai/sdk";
import { inference, type voice } from "@livekit/agents";
import * as anthropic from "@livekit/agents-plugin-anthropic";
import * as elevenlabs from "@livekit/agents-plugin-elevenlabs";
import * as google from "@livekit/agents-plugin-google";
import type { CallBrief } from "./call.ts";

type Env = Record<string, string | undefined>;

/** The models one call speaks with: a realtime model alone, or speech to text, a language model and a voice. */
export type StackModels = Pick<voice.AgentSessionOptions, "llm" | "stt" | "tts" | "turnHandling">;

export interface Stack {
  /** `realtime` hears and speaks in one model. `pipeline` chains three, so the voice stays the same whatever thinks. */
  kind: "realtime" | "pipeline";
  /** What the models are called, for the logs. */
  describe(env: Env): Record<string, string>;
  build(env: Env, call: CallBrief): StackModels;
}

const geminiLive = (env: Env) => env.GEMINI_LIVE_MODEL || "google/gemini-live";
/** Gemini's own name for the model, for calls made with our own Google key. */
const geminiDirect = (env: Env) => env.GEMINI_LIVE_MODEL?.replace(/^google\//, "") || "gemini-3.8-live";
const openaiRealtime = (env: Env) => env.OPENAI_REALTIME_MODEL || "openai/gpt-realtime-2.1";
const pipelineStt = (env: Env) => env.PIPELINE_STT || "deepgram/flux-general-en";
const claude = (env: Env) => env.CLAUDE_MODEL || "claude-haiku-5-5";
const elevenLabsModel = (env: Env) => env.ELEVENLABS_MODEL || "eleven_flash_v2_5";

/**
 * Every way a call can be voiced. The Worker names one per call (its
 * `VOICE_STACK` setting, or the `stack` a dev build asks for), so switching
 * needs no new app and no agent deploy. Add a stack by adding an entry.
 *
 * Realtime models and speech to text come through LiveKit Inference, which
 * needs no provider keys. Claude and ElevenLabs use their own, and so does
 * Gemini Live once `GEMINI_API_KEY` is set.
 */
export const STACKS: Record<string, Stack> = {
  "gemini-live": {
    kind: "realtime",
    describe: (env) => ({ llm: env.GEMINI_API_KEY ? `gemini/${geminiDirect(env)}` : geminiLive(env) }),
    build: (env) => ({
      llm: env.GEMINI_API_KEY
        ? new google.realtime.RealtimeModel({ apiKey: env.GEMINI_API_KEY, model: geminiDirect(env), ...(env.GEMINI_LIVE_VOICE ? { voice: env.GEMINI_LIVE_VOICE } : {}) })
        : realtime(env, geminiLive(env), env.GEMINI_LIVE_VOICE),
    }),
  },
  "openai-realtime": {
    kind: "realtime",
    describe: (env) => ({ llm: openaiRealtime(env) }),
    build: (env) => ({ llm: realtime(env, openaiRealtime(env), env.OPENAI_REALTIME_VOICE) }),
  },
  "claude-elevenlabs": {
    kind: "pipeline",
    describe: (env) => ({ stt: pipelineStt(env), llm: claude(env), tts: `elevenlabs/${elevenLabsModel(env)}` }),
    build: (env, call) => {
      if (!call.elevenlabsVoiceId) throw new Error(`No ElevenLabs voice for handler ${call.handler}.`);
      return {
        stt: pipelineStt(env),
        llm: new anthropic.LLM({ model: claude(env), client: new Anthropic({ apiKey: env.ANTHROPIC_API_KEY, fetch: quickThinking }) }),
        tts: new elevenlabs.TTS({
          apiKey: env.ELEVENLABS_API_KEY || env.ELEVEN_API_KEY,
          voiceId: call.elevenlabsVoiceId,
          model: elevenLabsModel(env),
        }),
        turnHandling: { turnDetection: "stt" },
      };
    },
  },
};

export const DEFAULT_STACK = "claude-elevenlabs";

/** The stack the call asked for, else the agent's own `VOICE_STACK`, else Claude with ElevenLabs. */
export function resolveStack(asked: string, env: Env): { id: string; stack: Stack; fellBack: boolean } {
  if (Object.hasOwn(STACKS, asked)) return { id: asked, stack: STACKS[asked], fellBack: false };
  const own = env.VOICE_STACK ?? "";
  const id = Object.hasOwn(STACKS, own) ? own : DEFAULT_STACK;
  return { id, stack: STACKS[id], fellBack: asked !== "" };
}

function realtime(env: Env, model: string, voice: string | undefined): inference.RealtimeModel {
  return new inference.RealtimeModel({ model, apiKey: env.LIVEKIT_API_KEY, apiSecret: env.LIVEKIT_API_SECRET, ...(voice ? { voice } : {}) });
}

/**
 * Thinking off where the model allows it, for the fastest spoken reply. The
 * same rule as `thinkingFor` in `workers/api/src/claude.ts`.
 */
export function thinkingFor(model: string): { type: string } | undefined {
  if (model.startsWith("claude-sonnet-5-5")) return { type: "between_tools" };
  if (model.startsWith("claude-haiku-5-5")) return { type: "disabled" };
  return undefined;
}

/** Adds [thinkingFor] to a Messages request body that doesn't set thinking itself. */
export function withQuickThinking(body: string): string {
  let request: Record<string, unknown>;
  try {
    request = JSON.parse(body);
  } catch {
    return body;
  }
  if (typeof request.model !== "string" || !Array.isArray(request.messages) || request.thinking !== undefined) return body;
  const thinking = thinkingFor(request.model);
  return thinking ? JSON.stringify({ ...request, thinking }) : body;
}

/** The Anthropic plugin has no thinking option, so it's set on the way out. */
const quickThinking = (async (url: string | URL, init?: RequestInit) => {
  if (typeof init?.body !== "string") return fetch(url, init);
  const headers = new Headers(init.headers);
  headers.delete("content-length");
  return fetch(url, { ...init, headers, body: withQuickThinking(init.body) });
}) as unknown as NonNullable<ConstructorParameters<typeof Anthropic>[0]>["fetch"];
