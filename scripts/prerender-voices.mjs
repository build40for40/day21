#!/usr/bin/env node
// Renders each handler's fixed lines to audio with ElevenLabs, once, by hand.
//
//   node scripts/prerender-voices.mjs --dry-run
//   ELEVENLABS_API_KEY=... node scripts/prerender-voices.mjs
//
// Options: --dry-run, --all (include the fast follows), --handler wren,hale,
// --model <id>, --force (render files that already exist).

import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { basename, dirname, join, relative } from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..");
const VOICES = join(ROOT, "workers/api/src/voices.json");
const RAW_DIR = join(ROOT, "apps/mobile/android/app/src/main/res/raw");
const ASSET_DIR = join(ROOT, "apps/mobile/assets/voice");
const API = "https://api.elevenlabs.io/v1";
const OUTPUT_FORMAT = "mp3_44100_128";

// US dollars per 1,000 characters, from the pricing page on 30 November 2026.
const PRICE_PER_1000 = {
  eleven_v4: 0.08,
  eleven_v3: 0.08,
  eleven_multilingual_v2: 0.08,
  eleven_flash_v2_5: 0.04,
};
// The docs list eleven_v4 under the Text to Dialogue API. Whether the plain
// Text to Speech endpoint also takes it wasn't confirmed, so v4 goes through
// dialogue and every other model through speech.
const DIALOGUE_MODELS = new Set(["eleven_v4"]);
const DEFAULT_MODEL = "eleven_v4";

function parseArgs(argv) {
  const options = { dryRun: false, all: false, force: false, model: DEFAULT_MODEL, handlers: null };
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (arg === "--dry-run") options.dryRun = true;
    else if (arg === "--all") options.all = true;
    else if (arg === "--force") options.force = true;
    else if (arg === "--model") options.model = argv[++i];
    else if (arg === "--handler") options.handlers = (argv[++i] ?? "").split(",").filter(Boolean);
    else fail(`Unknown option ${arg}. Options: --dry-run, --all, --handler <ids>, --model <id>, --force.`);
  }
  if (!(options.model in PRICE_PER_1000)) fail(`Unknown model ${options.model}. Known: ${Object.keys(PRICE_PER_1000).join(", ")}.`);
  return options;
}

function fail(message) {
  console.error(message);
  process.exit(1);
}

const snake = (camel) => camel.replace(/[A-Z]/g, (letter) => `_${letter.toLowerCase()}`);
const renderable = (line) => !line.includes("{");
const pools = (handler) => ({ ...handler.lines, callGreeting: handler.callGreeting });

/** One file per sting and per line that has no placeholder. */
function jobsFor(handler, voiceId) {
  const jobs = [];
  for (const [rung, text] of Object.entries(handler.stings)) {
    // Named like the channel in apps/mobile/lib/escalation/alerts.dart.
    jobs.push({ kind: "sting", text, voiceId, file: join(RAW_DIR, `${handler.id}_${snake(rung)}.mp3`) });
  }
  for (const [rung, lines] of Object.entries(pools(handler))) {
    lines.forEach((text, index) => {
      if (!renderable(text)) return;
      const number = String(index + 1).padStart(2, "0");
      jobs.push({ kind: "line", text, voiceId, file: join(ASSET_DIR, handler.id, `${snake(rung)}_${number}.mp3`) });
    });
  }
  return jobs;
}

async function render(job, model, key) {
  const dialogue = DIALOGUE_MODELS.has(model);
  const url = dialogue ? `${API}/text-to-dialogue?output_format=${OUTPUT_FORMAT}` : `${API}/text-to-speech/${job.voiceId}?output_format=${OUTPUT_FORMAT}`;
  const body = dialogue ? { inputs: [{ text: job.text, voice_id: job.voiceId }], model_id: model } : { text: job.text, model_id: model };
  const response = await fetch(url, {
    method: "POST",
    headers: { "xi-api-key": key, "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
  if (!response.ok) {
    const detail = (await response.text()).slice(0, 300);
    const hint = dialogue ? " If this account can't use the dialogue endpoint, try --model eleven_v3." : "";
    fail(`ElevenLabs said ${response.status} for "${job.text}": ${detail}${hint}`);
  }
  mkdirSync(dirname(job.file), { recursive: true });
  writeFileSync(job.file, Buffer.from(await response.arrayBuffer()));
}

const options = parseArgs(process.argv.slice(2));
const data = JSON.parse(readFileSync(VOICES, "utf8"));
const known = data.handlers.map((handler) => handler.id);
for (const id of options.handlers ?? []) {
  if (!known.includes(id)) fail(`Unknown handler ${id}. Known: ${known.join(", ")}.`);
}
const chosen = data.handlers.filter((handler) => (options.handlers ? options.handlers.includes(handler.id) : options.all || handler.registered));

const key = process.env.ELEVENLABS_API_KEY?.trim();
if (!options.dryRun && !key) {
  fail(
    [
      "ELEVENLABS_API_KEY isn't set, so nothing was rendered.",
      "Run with --dry-run to see what would be made and what it would cost, or set the key in this shell:",
      "  ELEVENLABS_API_KEY=... node scripts/prerender-voices.mjs",
    ].join("\n"),
  );
}

let totalFiles = 0;
let totalChars = 0;
const sounds = [];
for (const handler of chosen) {
  const voice = handler.voice.candidates.find((candidate) => candidate.voiceId);
  if (!voice) fail(`${handler.name} has no voice id yet. Add one to workers/api/src/voices.json.`);
  const jobs = jobsFor(handler, voice.voiceId);
  const todo = jobs.filter((job) => options.force || !existsSync(job.file));
  const chars = todo.reduce((sum, job) => sum + job.text.length, 0);
  const live = Object.values(pools(handler))
    .flat()
    .filter((line) => !renderable(line)).length;
  console.log(`\n${handler.name} (${handler.id}), voice ${voice.name} ${voice.voiceId}${handler.registered ? "" : ", not registered in the app yet"}`);
  console.log(`  ${todo.length} files, ${chars} characters. ${jobs.length - todo.length} already there, ${live} lines left live because they have placeholders.`);
  for (const job of todo) {
    console.log(`  ${options.dryRun ? "would write" : "writing"} ${relative(ROOT, job.file)}  "${job.text}"`);
    if (!options.dryRun) await render(job, options.model, key);
  }
  totalFiles += todo.length;
  totalChars += chars;
  sounds.push(...jobs.filter((job) => job.kind === "sting").map((job) => basename(job.file, ".mp3")));
}

const cost = (totalChars / 1000) * PRICE_PER_1000[options.model];
console.log(`\n${options.dryRun ? "Dry run: would render" : "Rendered"} ${totalFiles} files, ${totalChars} characters, on ${options.model}.`);
console.log(`Estimated cost: $${cost.toFixed(2)} at $${PRICE_PER_1000[options.model].toFixed(2)} per 1,000 characters. One take each.`);
console.log(`\nOnce the stings are in res/raw, list them in bundledSounds in apps/mobile/lib/escalation/alerts.dart:\n  ${sounds.map((name) => `'${name}'`).join(", ")}`);
