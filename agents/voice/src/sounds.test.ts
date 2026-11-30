import { initializeLogger } from "@livekit/agents";
import { describe, expect, it } from "vitest";
import { ReadableStream } from "node:stream/web";
import { soundFrames, splitCues, withSounds, type Part } from "./sounds.ts";

async function* chunks(...pieces: string[]) {
  yield* pieces;
}

async function collect<T>(items: AsyncIterable<T>): Promise<T[]> {
  const out: T[] = [];
  for await (const item of items) out.push(item);
  return out;
}

initializeLogger({ pretty: false, level: "warn" });

const joined = (parts: Part[]) => parts.map((p) => ("sound" in p ? `<${p.sound}>` : p.text)).join("");

describe("splitCues", () => {
  it("splits the words around each cue, even when a cue arrives in pieces", async () => {
    const parts = await collect(splitCues(chunks("Hold the line. [", "[scram", "bler]", "] Agent, this is Mum. Mum out. [[click]]")));
    expect(joined(parts)).toBe("Hold the line. <scrambler> Agent, this is Mum. Mum out. <click>");
    expect(parts.filter((p) => "sound" in p)).toEqual([{ sound: "scrambler" }, { sound: "click" }]);
  });

  it("leaves a stray bracket as words", async () => {
    expect(joined(await collect(splitCues(chunks("Line [", "two"))))).toBe("Line [two");
  });
});

describe("withSounds", () => {
  it("speaks each stretch of words separately and plays the sound between them", async () => {
    const spoken: string[] = [];
    const frame = (label: string) => ({ label }) as never;
    const audio = withSounds(chunks("Securing line. [[scrambler]] Line is secure."), async (words) => {
      const text = (await collect(words)).join("");
      spoken.push(text);
      return new ReadableStream({ start: (out) => (out.enqueue(frame(text.trim())), out.close()) });
    });
    const frames = await collect(audio);
    expect(spoken.map((t) => t.trim())).toEqual(["Securing line.", "Line is secure."]);
    expect(frames.length).toBe(2 + soundFrames("scrambler").length);
    expect(frames[0]).toEqual(frame("Securing line."));
    expect(frames.at(-1)).toEqual(frame("Line is secure."));
  });

  it("has every sound the Worker's themes can ask for", () => {
    for (const id of ["click", "scrambler", "static", "chime"]) expect(soundFrames(id).length, id).toBeGreaterThan(0);
    expect(soundFrames("nonsense")).toEqual([]);
  });
});
