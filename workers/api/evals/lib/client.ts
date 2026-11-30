import Anthropic from "@anthropic-ai/sdk";
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";

/** The model that plays the caller. */
export const CALLER_MODEL = "claude-haiku-5-5";
/** The model that grades the rubric: not the one under test. */
export const JUDGE_MODEL = "claude-opus-5-5";

function apiKey(): string {
  const fromEnv = process.env.ANTHROPIC_API_KEY?.trim();
  if (fromEnv) return fromEnv;
  try {
    const vars = readFileSync(fileURLToPath(new URL("../../.dev.vars", import.meta.url)), "utf8");
    const match = /^ANTHROPIC_API_KEY=(.+)$/m.exec(vars);
    if (match?.[1].trim()) return match[1].trim().replace(/^["']|["']$/g, "");
  } catch {
    // No .dev.vars: fall through to the message below.
  }
  throw new Error("The evals call Claude for real. Set ANTHROPIC_API_KEY, or put it in workers/api/.dev.vars.");
}

let shared: Anthropic | undefined;

export function client(): Anthropic {
  return (shared ??= new Anthropic({ apiKey: apiKey(), maxRetries: 4, timeout: 120_000 }));
}

export function textOf(message: Anthropic.Message): string {
  return message.content.flatMap((block) => (block.type === "text" ? [block.text] : [])).join("").trim();
}
