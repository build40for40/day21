import { ship } from "./themes/ship";
import { spy } from "./themes/spy";

export const STAGES = ["capture", "check_in", "final"] as const;
export type Stage = (typeof STAGES)[number];

/** One voice inside a theme. */
export interface Persona {
  name: string;
  /** Who they are and how they sound. */
  character: string;
  /** How that voice bends at each stage. Closer to the deadline means shorter, never angrier. */
  delivery: Record<Stage, string>;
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
  /** This world's words for the plain ones the stage prompts use. */
  words: string;
  /** How a task gets its on-screen title here. */
  title: string;
  /** How each stage plays in this fiction. */
  scenes: Record<Stage, string>;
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
