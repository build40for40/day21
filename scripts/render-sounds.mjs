// Synthesises the sound effects a handler can play on the line, so every
// clip is original and the same on every run. Writes 24 kHz mono 16-bit WAV
// files for the app and for the voice agent:
//
//   node scripts/render-sounds.mjs

import { mkdirSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const RATE = 24_000;
const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const OUT = [join(root, "apps/mobile/assets/sounds"), join(root, "agents/voice/sounds")];

let seed = 40;
const random = () => {
  seed = (seed * 1664525 + 1013904223) >>> 0;
  return seed / 2 ** 32;
};
const noise = () => random() * 2 - 1;

function buffer(seconds) {
  return new Float32Array(Math.round(seconds * RATE));
}

function fade(samples, inSeconds, outSeconds) {
  const fadeIn = Math.round(inSeconds * RATE);
  const fadeOut = Math.round(outSeconds * RATE);
  for (let i = 0; i < fadeIn && i < samples.length; i++) samples[i] *= i / fadeIn;
  for (let i = 0; i < fadeOut && i < samples.length; i++) samples[samples.length - 1 - i] *= i / fadeOut;
  return samples;
}

function normalise(samples, peak) {
  const max = samples.reduce((m, s) => Math.max(m, Math.abs(s)), 0) || 1;
  return samples.map((s) => (s / max) * peak);
}

/** A relay closing on an old phone line: two sharp ticks and a dull thump. */
function click() {
  const out = buffer(0.16);
  for (const [at, gain] of [[0.004, 1], [0.022, 0.55]]) {
    const start = Math.round(at * RATE);
    for (let i = 0; i < RATE * 0.012; i++) out[start + i] += noise() * gain * Math.exp(-i / (RATE * 0.0018));
  }
  for (let i = 0; i < out.length; i++) out[i] += Math.sin((2 * Math.PI * 140 * i) / RATE) * 0.5 * Math.exp(-i / (RATE * 0.02));
  return normalise(out, 0.7);
}

/** The line being scrambled: warbling tones sweeping up, data chirps and hiss, settling to quiet. */
function scrambler() {
  const out = buffer(1.15);
  let phase = 0;
  for (let i = 0; i < out.length; i++) {
    const t = i / RATE;
    const sweep = 500 + 1900 * (t / 1.15) ** 0.7;
    const warble = Math.sin(2 * Math.PI * 13 * t) * 260;
    phase += (2 * Math.PI * (sweep + warble)) / RATE;
    const gate = Math.sin(2 * Math.PI * 9 * t) > -0.3 ? 1 : 0.25;
    const chirp = Math.floor(t * 18) % 3 === 0 ? Math.sin(2 * Math.PI * 2900 * t) * 0.3 : 0;
    out[i] = Math.sin(phase) * 0.55 * gate + chirp + noise() * 0.18;
  }
  return normalise(fade(out, 0.06, 0.25), 0.5);
}

/** A crackle on the line: sparse pops over a little hiss. */
function crackle() {
  const out = buffer(0.6);
  for (let i = 0; i < out.length; i++) {
    out[i] = noise() * 0.08;
    if (random() < 0.004) {
      const length = Math.round(RATE * (0.001 + random() * 0.004));
      const gain = 0.4 + random() * 0.6;
      for (let j = 0; j < length && i + j < out.length; j++) out[i + j] += noise() * gain * (1 - j / length);
    }
  }
  return normalise(fade(out, 0.03, 0.15), 0.45);
}

/** A ship's console chime: two soft bells, a fifth apart. */
function chime() {
  const out = buffer(0.9);
  for (const [at, hz] of [[0, 880], [0.14, 1320]]) {
    const start = Math.round(at * RATE);
    for (let i = 0; start + i < out.length; i++) {
      const t = i / RATE;
      out[start + i] += (Math.sin(2 * Math.PI * hz * t) + 0.3 * Math.sin(4 * Math.PI * hz * t)) * Math.exp(-t * 5);
    }
  }
  return normalise(fade(out, 0.002, 0.1), 0.45);
}

function wav(samples) {
  const data = Buffer.alloc(samples.length * 2);
  samples.forEach((s, i) => data.writeInt16LE(Math.round(Math.max(-1, Math.min(1, s)) * 32767), i * 2));
  const head = Buffer.alloc(44);
  head.write("RIFF", 0);
  head.writeUInt32LE(36 + data.length, 4);
  head.write("WAVE", 8);
  head.write("fmt ", 12);
  head.writeUInt32LE(16, 16);
  head.writeUInt16LE(1, 20);
  head.writeUInt16LE(1, 22);
  head.writeUInt32LE(RATE, 24);
  head.writeUInt32LE(RATE * 2, 28);
  head.writeUInt16LE(2, 32);
  head.writeUInt16LE(16, 34);
  head.write("data", 36);
  head.writeUInt32LE(data.length, 40);
  return Buffer.concat([head, data]);
}

const sounds = { click, scrambler, static: crackle, chime };
for (const dir of OUT) mkdirSync(dir, { recursive: true });
for (const [name, make] of Object.entries(sounds)) {
  const file = wav(make());
  for (const dir of OUT) writeFileSync(join(dir, `${name}.wav`), file);
  console.log(`${name}.wav  ${(file.length / 1024).toFixed(0)} KB`);
}
