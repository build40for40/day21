import { initializeLogger } from "@livekit/agents";
import { describe, expect, it } from "vitest";
import type { CallBrief } from "./call.ts";
import { DEFAULT_STACK, STACKS, resolveStack, withQuickThinking } from "./stacks.ts";

const call: CallBrief = {
  stack: "",
  handler: "mum",
  stage: "final",
  instructions: "You are Mum.",
  opening: "Speak first.",
  ritual: "",
  tool: { name: "close_mission", description: "Closes the task.", inputSchema: { type: "object", properties: {} } },
  tools: [{ name: "close_mission", description: "Closes the task.", inputSchema: { type: "object", properties: {} }, ends: true }],
  elevenlabsVoiceId: "fake-voice-id",
  maxMinutes: 45,
};

initializeLogger({ pretty: false, level: "silent" });

describe("resolveStack", () => {
  it("uses the stack the call asks for", () => {
    for (const id of Object.keys(STACKS)) expect(resolveStack(id, {})).toMatchObject({ id, fellBack: false });
  });

  it("falls back to the agent's own setting, then to the default, and says so", () => {
    expect(resolveStack("", { VOICE_STACK: "openai-realtime" })).toMatchObject({ id: "openai-realtime", fellBack: false });
    expect(resolveStack("made-up", { VOICE_STACK: "also-made-up" })).toMatchObject({ id: DEFAULT_STACK, fellBack: true });
    expect(resolveStack("constructor", {})).toMatchObject({ id: DEFAULT_STACK, fellBack: true });
  });
});

describe("STACKS", () => {
  it("names its models, and takes them from the environment", () => {
    expect(STACKS["gemini-live"].describe({})).toEqual({ llm: "google/gemini-live" });
    expect(STACKS["gemini-live"].describe({ GEMINI_API_KEY: "fake-gemini-key" })).toEqual({ llm: "gemini/gemini-3.8-live" });
    expect(STACKS["gemini-live"].describe({ GEMINI_API_KEY: "fake-gemini-key", GEMINI_LIVE_MODEL: "google/gemini-3.1-flash-live-preview" })).toEqual({ llm: "gemini/gemini-3.1-flash-live-preview" });
    expect(STACKS["openai-realtime"].describe({ OPENAI_REALTIME_MODEL: "openai/gpt-realtime-mini" })).toEqual({ llm: "openai/gpt-realtime-mini" });
    expect(STACKS["claude-elevenlabs"].describe({})).toEqual({ stt: "deepgram/flux-general-en", llm: "claude-haiku-5-5", tts: "elevenlabs/eleven_flash_v2_5" });
  });

  it("builds a realtime stack as one model and the pipeline as three", () => {
    const env = { LIVEKIT_API_KEY: "APIfake", LIVEKIT_API_SECRET: "fake-secret", ANTHROPIC_API_KEY: "fake-anthropic-key", ELEVENLABS_API_KEY: "fake-elevenlabs-key" };
    const realtime = STACKS["gemini-live"].build(env, call);
    expect(realtime.llm).toBeDefined();
    expect(realtime.stt).toBeUndefined();
    expect(realtime.tts).toBeUndefined();

    const direct = STACKS["gemini-live"].build({ GEMINI_API_KEY: "fake-gemini-key" }, call);
    expect((direct.llm as { model: string }).model).toBe("gemini-3.8-live");

    const pipeline = STACKS["claude-elevenlabs"].build(env, call);
    expect(pipeline.stt).toBe("deepgram/flux-general-en");
    expect(pipeline.llm).toBeDefined();
    expect(pipeline.tts).toBeDefined();
    expect(pipeline.turnHandling).toEqual({ turnDetection: "stt" });
  });

  it("won't build the ElevenLabs stack for a handler with no voice", () => {
    expect(() => STACKS["claude-elevenlabs"].build({}, { ...call, elevenlabsVoiceId: null })).toThrow(/No ElevenLabs voice/);
  });
});

describe("withQuickThinking", () => {
  const request = (extra: Record<string, unknown>) => JSON.stringify({ messages: [{ role: "user", content: "Done." }], ...extra });

  it("turns thinking off for Haiku and down for Sonnet", () => {
    expect(JSON.parse(withQuickThinking(request({ model: "claude-haiku-5-5" }))).thinking).toEqual({ type: "disabled" });
    expect(JSON.parse(withQuickThinking(request({ model: "claude-sonnet-5-5" }))).thinking).toEqual({ type: "between_tools" });
  });

  it("leaves everything else alone", () => {
    const set = request({ model: "claude-haiku-5-5", thinking: { type: "enabled" } });
    expect(withQuickThinking(set)).toBe(set);
    const other = request({ model: "claude-something-else" });
    expect(withQuickThinking(other)).toBe(other);
    expect(withQuickThinking("not json")).toBe("not json");
  });
});
