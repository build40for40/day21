import type { SoundId } from "../sounds";
import { ship } from "./themes/ship";
import { spy } from "./themes/spy";

export const STAGES = ["capture", "check_in", "final"] as const;
export type Stage = (typeof STAGES)[number];

/**
 * The plain words the stage briefs use for things a theme renames. Each theme
 * gives its own word for every one of them, so a brief can say "the quick
 * route" and Mum still says "the side entrance".
 */
export const PLAIN_WORDS = {
  task: "the task",
  target: "whatever stands between them and the task (a company, a queue, a form)",
  notes: "the notes on the task",
  briefing: "telling you about a task",
  checkIns: "your scheduled calls",
  stakes: "what missing it would cost",
  knowHow: "practical know-how about the task",
  obviousRoute: "the obvious route",
  quickRoute: "the quick route",
  fallback: "the fallback",
  fallbackWords: "the exact words to say",
  trap: "the thing that tends to derail people",
  missed: "a task that wasn't done in time",
  retry: "a fresh go at it",
  ending: "the end of a task",
} as const;
export type Slot = keyof typeof PLAIN_WORDS;

/** One voice inside a theme. */
export interface Persona {
  name: string;
  /** Who they are and how they sound. */
  character: string;
  /** How that voice bends at each stage. Closer to the deadline means shorter, never angrier. */
  delivery: Record<Stage, string>;
}

/** A moment the handler plays the same way every time, with lines in its voice to copy the shape of. */
export interface SetPiece {
  moment: string;
  lines: string[];
}

/**
 * Everything that changes when the user picks a different fiction. The stage
 * prompts in `stages.ts` talk about "the person", "the task" and "your
 * character" in plain words, and a theme says how those look in its world.
 */
export interface Theme {
  id: string;
  /** What the handler calls the person. Never a gender or a description. */
  player: string;
  /** The fiction: who the handler is to the person, where they sit, and what stays out of this world. */
  world: string;
  /** This world's word for each plain one the stage briefs use. */
  words: Record<Slot, string>;
  /** How a task gets its on-screen title here. */
  title: string;
  /** How each stage plays in this fiction. */
  scenes: Record<Stage, string>;
  /** The set pieces of each stage, with lines in the house style. */
  playbook: Record<Stage, SetPiece[]>;
  /** A short reference call for each stage: the voice to copy, never the facts. */
  examples: Record<Stage, string>;
  /** The sounds this world may play on the line, and when. */
  sounds: { id: SoundId; when: string }[];
  /** The shape of the closing script for each ending. */
  endings: { success: string; failure: string; stoodDown: string };
  personas: Record<string, Persona>;
}

/** Every theme that's written. A handler is live once its id is in [HANDLER_IDS]. */
export const THEMES: readonly Theme[] = [spy, ship];

export const HANDLER_IDS = ["mum"] as const;
export type HandlerId = (typeof HANDLER_IDS)[number];

export function isHandlerId(value: unknown): value is HandlerId {
  return typeof value === "string" && (HANDLER_IDS as readonly string[]).includes(value);
}

export function isStage(value: unknown): value is Stage {
  return typeof value === "string" && (STAGES as readonly string[]).includes(value);
}

/** The theme a handler belongs to, and that handler's persona. */
export function castFor(handler: string): { theme: Theme; persona: Persona } {
  for (const theme of THEMES) {
    const persona = theme.personas[handler];
    if (persona) return { theme, persona };
  }
  throw new Error(`No theme has a handler called ${handler}`);
}
