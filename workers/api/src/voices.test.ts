import { describe, expect, it } from "vitest";
import { HANDLER_IDS, castFor } from "./prompts/theme";
import { HANDLER_VOICES, LINE_RUNGS, PLACEHOLDERS, STING_RUNGS, handlerVoice, isRenderable, voiceIdFor } from "./voices";

const ALWAYS_RENDERABLE = ["debrief", "standDown", "callGreeting"];
const pools = (handler: (typeof HANDLER_VOICES)[number]) => ({ ...handler.lines, callGreeting: handler.callGreeting });
const BORROWED_OR_UNKIND = [
  /choose to accept/i,
  /self.destruct/i,
  /squeaky bum/i,
  /hairdryer/i,
  /hey,? listen/i,
  /shall not pass/i,
  /never late/i,
  /following takes place/i,
  /you forgot/i,
  /\bfail/i,
  /\bstreak/i,
  /\bhurry up\b/i,
  /\b(sir|ma'am|madam|mate|love|lad|lass)\b/i,
  /\b(damn|hell|bloody|pint|beer|pub|gun|kill|dead|die)\b/i,
];

const everyLine = HANDLER_VOICES.flatMap((handler) => [
  ...Object.entries(pools(handler)).flatMap(([rung, lines]) => lines.map((line) => ({ handler: handler.id, rung, line }))),
  ...Object.entries(handler.stings).map(([rung, line]) => ({ handler: handler.id, rung: `sting:${rung}`, line })),
]);

describe("handler voices", () => {
  it("registers exactly the handlers the personas know, with the fast follows waiting", () => {
    const registered = HANDLER_VOICES.filter((handler) => handler.registered);
    expect(registered.map((handler) => handler.id)).toEqual([...HANDLER_IDS]);
    for (const handler of registered) {
      const { theme, persona } = castFor(handler.id);
      expect(handler).toMatchObject({ name: persona.name, pack: theme.id, callsPlayer: theme.player });
    }
    expect(HANDLER_VOICES.filter((handler) => !handler.registered).map((handler) => [handler.id, handler.callsPlayer])).toEqual([
      ["tally", "Captain"],
      ["bernie", "Skip"],
      ["thistle", "Traveller"],
    ]);
    expect(handlerVoice("nobody")).toBeUndefined();
  });

  it("wires each handler to its own ElevenLabs voice", () => {
    const wired = HANDLER_VOICES.map((handler) => voiceIdFor(handler));
    for (const id of wired) expect(id).toMatch(/^[A-Za-z0-9]{20}$/);
    expect(new Set(wired).size).toBe(HANDLER_VOICES.length);
  });

  it("keeps each Voice Design prompt inside ElevenLabs' limits and free of real names", () => {
    for (const { voice } of HANDLER_VOICES) {
      expect(voice.designPrompt.length).toBeGreaterThanOrEqual(20);
      expect(voice.designPrompt.length).toBeLessThanOrEqual(1000);
      expect(voice.designPrompt).not.toMatch(/accent|echo|phone/i);
    }
  });

  it("has at least 8 lines a rung, several of them ready to pre-render", () => {
    for (const handler of HANDLER_VOICES) {
      expect(Object.keys(handler.lines)).toEqual(LINE_RUNGS);
      for (const [rung, lines] of Object.entries(pools(handler))) {
        const label = `${handler.id} ${rung}`;
        expect(lines.length, label).toBeGreaterThanOrEqual(8);
        expect(new Set(lines).size, label).toBe(lines.length);
        expect(lines.filter(isRenderable).length, label).toBeGreaterThanOrEqual(ALWAYS_RENDERABLE.includes(rung) ? lines.length : 3);
      }
      expect(Object.keys(handler.stings)).toEqual(STING_RUNGS);
      for (const sting of Object.values(handler.stings)) expect(isRenderable(sting)).toBe(true);
    }
  });

  it("only uses the app's placeholders, and writes for the ear", () => {
    for (const { handler, rung, line } of everyLine) {
      const label = `${handler} ${rung}: ${line}`;
      for (const [, slot] of line.matchAll(/\{(\w*)\}/g)) expect(PLACEHOLDERS, label).toContain(slot);
      expect(line.replace(/\{\w+\}/g, ""), label).not.toMatch(/[{}[\]()–—;"]|\d/u);
      expect(line.length, label).toBeLessThanOrEqual(140);
    }
  });

  it("stays original and on the player's side", () => {
    for (const { handler, rung, line } of everyLine) {
      for (const pattern of BORROWED_OR_UNKIND) expect(line, `${handler} ${rung}`).not.toMatch(pattern);
    }
  });

  it("gets shorter as the nudges go on", () => {
    for (const handler of HANDLER_VOICES) {
      const nudges = handler.lines.nudge;
      expect(nudges.at(-1)!.length, handler.id).toBeLessThanOrEqual(30);
      expect(nudges.at(-1)!.length, handler.id).toBeLessThan(nudges[0].length);
    }
  });
});
