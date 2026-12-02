import { describe, expect, it } from "vitest";
import { parseCallBrief } from "./call.ts";

const sent = {
  v: 3,
  stack: "claude-elevenlabs",
  handler: "mum",
  stage: "check_in",
  instructions: "You are Mum.",
  opening: "Speak first.",
  ritual: "Securing line. [[scrambler]] Line is secure.",
  tool: { name: "end_call", description: "Ends the check-in.", input_schema: { type: "object", properties: {} } },
  elevenlabs_voice_id: "fake-voice-id",
  max_minutes: 30,
};

describe("parseCallBrief", () => {
  it("reads what the Worker sends", () => {
    expect(parseCallBrief(JSON.stringify(sent))).toEqual({
      stack: "claude-elevenlabs",
      handler: "mum",
      stage: "check_in",
      instructions: "You are Mum.",
      opening: "Speak first.",
      ritual: "Securing line. [[scrambler]] Line is secure.",
      tool: { name: "end_call", description: "Ends the check-in.", inputSchema: { type: "object", properties: {} } },
      tools: [{ name: "end_call", description: "Ends the check-in.", inputSchema: { type: "object", properties: {} }, ends: true }],
      elevenlabsVoiceId: "fake-voice-id",
      maxMinutes: 30,
    });
  });

  it("fills in what's optional", () => {
    const { stack: _stack, elevenlabs_voice_id: _voice, max_minutes: _minutes, ritual: _ritual, ...rest } = sent;
    expect(parseCallBrief(JSON.stringify(rest))).toMatchObject({ stack: "", elevenlabsVoiceId: null, maxMinutes: 45, ritual: "" });
  });

  it("reads the daily guide's tools, where tick_item hands its answer back to the handler", () => {
    const tick = { name: "tick_item", description: "Ticks one thing.", input_schema: { type: "object", properties: {} }, ends: false };
    const tools = [tick, { ...sent.tool, ends: true }];
    expect(parseCallBrief(JSON.stringify({ ...sent, stage: "daily", tools })).tools.map((t) => [t.name, t.ends])).toEqual([
      ["tick_item", false],
      ["end_call", true],
    ]);
  });

  it("refuses a dispatch with no briefing", () => {
    expect(() => parseCallBrief("")).toThrow(/isn't JSON/);
    expect(() => parseCallBrief(JSON.stringify({ ...sent, instructions: " " }))).toThrow(/no instructions/);
    expect(() => parseCallBrief(JSON.stringify({ ...sent, tool: null }))).toThrow(/no tool/);
    expect(() => parseCallBrief(JSON.stringify({ ...sent, tool: { name: "end_call", description: "x" } }))).toThrow(/no tool/);
  });
});
