import data from "./voices.json";

export interface VoiceCandidate {
  name: string;
  label: string;
  /** Null until someone runs Voice Design and pastes the id in. */
  voiceId: string | null;
  source: string;
}

export interface HandlerVoiceData {
  id: string;
  pack: string;
  name: string;
  callsPlayer: string;
  /** False for the fast follows: written and voiced, but not in `HANDLER_IDS` or the app's picker yet. */
  registered: boolean;
  voice: { description: string; candidates: VoiceCandidate[]; designPrompt: string };
  /** A few spoken words per notification channel, keyed by rung. */
  stings: Record<string, string>;
  /** Mirrors the pools in `apps/mobile/lib/handlers/handlers.dart`, which a test there holds to this file. */
  lines: Record<string, string[]>;
  /** The first thing said when the call is answered. Nothing plays these yet. */
  callGreeting: string[];
}

/** Every handler with a voice: the two live ones and the three fast follows. */
export const HANDLER_VOICES: readonly HandlerVoiceData[] = data.handlers;
export const LINE_RUNGS: readonly string[] = data.rungs;
export const STING_RUNGS: readonly string[] = data.stingRungs;
export const PLACEHOLDERS: readonly string[] = data.placeholders;

export function handlerVoice(id: unknown): HandlerVoiceData | undefined {
  return HANDLER_VOICES.find((handler) => handler.id === id);
}

/** The first candidate that has an id: candidates are listed in order of preference. */
export function voiceIdFor(handler: HandlerVoiceData): string | undefined {
  return handler.voice.candidates.find((candidate) => candidate.voiceId)?.voiceId ?? undefined;
}

/** Only a line with no `{placeholder}` can be rendered to audio ahead of time. */
export function isRenderable(line: string): boolean {
  return !line.includes("{");
}
