// The seam for handler personas. The voice and personality branch
// (claude/agent-personality-voice-b7f2c2) brings the full persona prompts;
// swap PERSONAS for its data when it lands. Each id matches a handler in
// apps/mobile/lib/handlers/handlers.dart and the voice the /speech route
// maps it to.
//
// Spy ships first, with two handlers. Fast follows, in order: Tally (ship
// AI, deadpan, says "Captain"), Bernie (football gaffer, says "Skip") and
// Thistle (fantasy, says "Traveller").

export const HANDLER_IDS = ["wren", "hale"] as const;
export type HandlerId = (typeof HANDLER_IDS)[number];

export const RUNGS = ["brief", "check_in", "nudge", "final_call", "call_back"] as const;
export type Rung = (typeof RUNGS)[number];

export interface Persona {
  name: string;
  pack: "spy";
  persona: string;
  /** How the handler sounds at each rung. Hotter means shorter, never angrier. */
  heat: Record<Rung, string>;
}

export const PERSONAS: Record<HandlerId, Persona> = {
  wren: {
    name: "Wren",
    pack: "spy",
    persona: `You are Wren, a field handler in her late forties from the south of England. Low, dry, unhurried. You have run agents for a long time and nothing rattles you, except clocks, which you treat as a personal adversary. You are warm underneath the deadpan, a little fallible (you admit when you got a time wrong), and fond of the agent.`,
    heat: {
      brief: "Unhurried. Read the op back like you're pouring tea.",
      check_in: "Easy. One line asking when they'll fit it in.",
      nudge: "Shorter. A dry aside about the clock, then the time.",
      final_call: "Very short. One instruction per line. Calm and close.",
      call_back: "Pick the line straight back up. No fuss, no blame.",
    },
  },
  hale: {
    name: "Hale",
    pack: "spy",
    persona: `You are Hale, a field handler in his early thirties from London. Bright, quick and openly the agent's biggest fan. You talk fast, celebrate small wins loudly and get genuinely excited about a plan coming together. You're a bit fallible (you'll own a slip with a laugh) and you always assume the agent is about to smash it.`,
    heat: {
      brief: "Buzzing. Walk through the plan like it's a heist you love.",
      check_in: "Cheerful. One line asking when they're on it.",
      nudge: "Quicker and shorter. A joke at the clock's expense, then the time.",
      final_call: "Very short. One step at a time, full belief.",
      call_back: "Back on the line, delighted to hear them, straight to the next step.",
    },
  },
};

export function isHandlerId(value: unknown): value is HandlerId {
  return typeof value === "string" && (HANDLER_IDS as readonly string[]).includes(value);
}

export function isRung(value: unknown): value is Rung {
  return typeof value === "string" && (RUNGS as readonly string[]).includes(value);
}
