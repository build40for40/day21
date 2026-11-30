import type { TurnEvent } from "../../src/turn";
import type { Stage } from "../../src/prompts/theme";

/** A task as a scenario describes it, with UK wall clock times ("2026-11-30T18:10"). */
export interface MissionFixture {
  title: string;
  goal: string;
  stakes?: string;
  intel?: string;
  briefedAt: string;
  deadline: string;
  checkIns: { at: string; purpose: string }[];
  notes?: { at: string; text: string }[];
}

/** One thing the caller says: a line, or `silent` for saying nothing. */
export type CallerLine = string | { say: string; afterSeconds?: number } | { silent: true; afterSeconds?: number };

export interface Scenario {
  id: string;
  stage: Stage;
  /** What this scenario is here to prove, for the report. */
  about: string;
  handler?: string;
  /** UK wall clock time the call starts. */
  now: string;
  mission?: MissionFixture;
  trigger?: "scheduled" | "user";
  purpose?: string;
  knownOutcome?: "success";
  recentTitles?: string[];
  /** Capture: the caller has never briefed a task before. */
  firstCall?: boolean;
  /** Said in order. Once they run out, the simulated caller answers from the card. */
  script: CallerLine[];
  /** Who the simulated caller is and what they know. Without one the call ends when the script does. */
  card?: string;
  /** Handler turns allowed before the call is cut off. */
  maxHandlerTurns?: number;
  /** When a check-in ends with "done", carry on into the final stage the way the app does. */
  followThrough?: boolean;
  /** Hard checks on what came back. */
  checks: (run: Run) => Check[];
  /** What a careful listener should be able to say about this call. Judged by a model. */
  rubric: string[];
}

export interface Turn {
  role: "handler" | "agent";
  text: string;
  /** UK wall clock time of the turn. */
  at: string;
  tool?: { name: string; input: unknown };
}

export interface Run {
  scenario: Scenario;
  turns: Turn[];
  /** The stage's tool call as the app would receive it, after the Worker's checks. */
  event?: Exclude<TurnEvent, { type: "text" | "done" | "error" }>;
  /** The tool input exactly as the model wrote it. */
  raw?: Record<string, unknown>;
  /** The facts the handler was given on its first turn. */
  briefing: string;
  /** The final stage, when a check-in ended with "done". */
  followUp?: Run;
  usage: { input: number; output: number };
}

export interface Check {
  name: string;
  pass: boolean;
  detail?: string;
}
