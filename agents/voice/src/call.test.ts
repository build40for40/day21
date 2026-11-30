import { describe, expect, it } from "vitest";
import { parseCallBrief } from "./call.ts";

const sent = {
  v: 1,
  stack: "claude-elevenlabs",
  handler: "mum",
  rung: "nudge",
  instructions: "You are Mum.",
  opening: "Speak first.",
  completion_tool: { name: "mission_accomplished", description: "Files the mission." },
  elevenlabs_voice_id: "fake-voice-id",
  max_minutes: 30,
};

describe("parseCallBrief", () => {
  it("reads what the Worker sends", () => {
    expect(parseCallBrief(JSON.stringify(sent))).toEqual({
      stack: "claude-elevenlabs",
      handler: "mum",
      rung: "nudge",
      instructions: "You are Mum.",
      opening: "Speak first.",
      completionTool: { name: "mission_accomplished", description: "Files the mission." },
      elevenlabsVoiceId: "fake-voice-id",
      maxMinutes: 30,
    });
  });

  it("fills in what's optional", () => {
    const { stack: _stack, elevenlabs_voice_id: _voice, max_minutes: _minutes, ...rest } = sent;
    expect(parseCallBrief(JSON.stringify(rest))).toMatchObject({ stack: "", elevenlabsVoiceId: null, maxMinutes: 45 });
  });

  it("refuses a dispatch with no briefing", () => {
    expect(() => parseCallBrief("")).toThrow(/isn't JSON/);
    expect(() => parseCallBrief(JSON.stringify({ ...sent, instructions: " " }))).toThrow(/no instructions/);
    expect(() => parseCallBrief(JSON.stringify({ ...sent, completion_tool: null }))).toThrow(/no completion_tool/);
  });
});
