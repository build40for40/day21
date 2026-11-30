import { AudioByteStream, type voice } from "@livekit/agents";
import { existsSync, readFileSync } from "node:fs";
import { ReadableStream, TransformStream, type WritableStreamDefaultWriter } from "node:stream/web";

type AudioFrame = NonNullable<Awaited<ReturnType<voice.Agent["ttsNode"]>>> extends ReadableStream<infer F> ? F : never;

/** A stretch of the handler's line: words to speak, or a sound to play. The cue syntax is the Worker's, in `src/sounds.ts`. */
export type Part = { text: string } | { sound: string };

const CUE = /\[\[([a-z]+)\]\]/;
const CUES = /\[\[([a-z]+)\]\]/g;
/** The start of a cue that hasn't finished arriving. */
const OPEN_CUE = /\[(?:\[[a-z]*\]?)?$/;

/** Splits streamed text around its sound cues, holding back a cue until it has fully arrived. */
export async function* splitCues(text: AsyncIterable<string>): AsyncGenerator<Part> {
  let pending = "";
  function* drain(end: boolean): Generator<Part> {
    for (;;) {
      const match = CUE.exec(pending);
      if (match) {
        if (match.index) yield { text: pending.slice(0, match.index) };
        yield { sound: match[1] };
        pending = pending.slice(match.index + match[0].length);
        continue;
      }
      const hold = end ? -1 : pending.search(OPEN_CUE);
      const ready = hold < 0 ? pending : pending.slice(0, hold);
      if (ready) yield { text: ready };
      pending = hold < 0 ? "" : pending.slice(hold);
      return;
    }
  }
  for await (const chunk of text) {
    pending += chunk;
    yield* drain(false);
  }
  yield* drain(true);
}

export function stripCues(text: string): string {
  return text.replace(CUES, " ").replace(/\s{2,}/g, " ").trim();
}

export function cuesIn(text: string): string[] {
  return [...text.matchAll(CUES)].map((match) => match[1]);
}

const SOUNDS = new URL("../sounds/", import.meta.url);
const loaded = new Map<string, AudioFrame[]>();

/** The sound's frames, read once from its 16-bit mono WAV. Empty for a sound we don't have. */
export function soundFrames(id: string): AudioFrame[] {
  const cached = loaded.get(id);
  if (cached) return cached;
  const file = new URL(`${id}.wav`, SOUNDS);
  const frames = /^[a-z]+$/.test(id) && existsSync(file) ? framesFromWav(readFileSync(file)) : [];
  loaded.set(id, frames);
  return frames;
}

export function framesFromWav(wav: Buffer): AudioFrame[] {
  if (wav.toString("ascii", 0, 4) !== "RIFF" || wav.toString("ascii", 8, 12) !== "WAVE") throw new Error("Not a WAV file.");
  let rate = 0;
  for (let at = 12; at + 8 <= wav.length; ) {
    const id = wav.toString("ascii", at, at + 4);
    const size = wav.readUInt32LE(at + 4);
    if (id === "fmt ") {
      if (wav.readUInt16LE(at + 8) !== 1 || wav.readUInt16LE(at + 10) !== 1 || wav.readUInt16LE(at + 22) !== 16) throw new Error("Sounds must be 16-bit mono PCM.");
      rate = wav.readUInt32LE(at + 12);
    }
    if (id === "data") {
      const data = wav.subarray(at + 8, at + 8 + size);
      const bytes = new AudioByteStream(rate, 1);
      return [...bytes.write(data), ...bytes.flush()] as AudioFrame[];
    }
    at += 8 + size + (size % 2);
  }
  throw new Error("The WAV file has no audio.");
}

export function soundStream(id: string): ReadableStream<AudioFrame> {
  const frames = soundFrames(id);
  return new ReadableStream<AudioFrame>({
    start(out) {
      for (const frame of frames) out.enqueue(frame);
      out.close();
    },
  });
}

/**
 * Speaks [text] through [speak], a stack's own TTS node, playing each sound cue
 * where it falls. The words either side of a cue are separate TTS requests,
 * so a sound lands exactly between them.
 */
export function withSounds(text: AsyncIterable<string>, speak: (text: ReadableStream<string>) => Promise<ReadableStream<AudioFrame> | null>): ReadableStream<AudioFrame> {
  let stopped = false;
  return new ReadableStream<AudioFrame>({
    async start(out) {
      const send = (frame: AudioFrame) => {
        if (!stopped) out.enqueue(frame);
      };
      let writer: WritableStreamDefaultWriter<string> | null = null;
      let playing: Promise<void> = Promise.resolve();
      const finishWords = async () => {
        if (!writer) return;
        await writer.close();
        writer = null;
        await playing;
      };
      try {
        for await (const part of splitCues(text)) {
          if (stopped) break;
          if ("sound" in part) {
            await finishWords();
            soundFrames(part.sound).forEach(send);
            continue;
          }
          if (!writer) {
            if (!part.text.trim()) continue;
            const words = new TransformStream<string, string>();
            writer = words.writable.getWriter();
            playing = speak(words.readable).then(async (audio) => {
              if (audio) for await (const frame of audio) send(frame);
            });
          }
          await writer.write(part.text);
        }
        await finishWords();
        if (!stopped) out.close();
      } catch (e) {
        if (!stopped) out.error(e);
      }
    },
    cancel() {
      stopped = true;
    },
  });
}
