/** What the Worker's `POST /calls` sends with the dispatch. Mirrors `CallBrief` in `workers/api/src/calls.ts`. */
export interface CallBrief {
  stack: string;
  handler: string;
  /** `capture`, `check_in` or `final`. */
  stage: string;
  instructions: string;
  opening: string;
  /** Played before the handler speaks, with `[[sound]]` cues. Empty for none. */
  ritual: string;
  /** The stage's one tool, with its JSON Schema as the Worker wrote it. */
  tool: { name: string; description: string; inputSchema: Record<string, unknown> };
  elevenlabsVoiceId: string | null;
  maxMinutes: number;
}

const DEFAULT_MAX_MINUTES = 45;

export function parseCallBrief(metadata: string): CallBrief {
  let raw: unknown;
  try {
    raw = JSON.parse(metadata);
  } catch {
    throw new Error("The dispatch metadata isn't JSON.");
  }
  if (typeof raw !== "object" || raw === null) throw new Error("The dispatch metadata isn't an object.");
  const input = raw as Record<string, unknown>;
  const text = (key: string): string => {
    const value = input[key];
    if (typeof value !== "string" || !value.trim()) throw new Error(`The dispatch metadata has no ${key}.`);
    return value;
  };
  const tool = input.tool as Record<string, unknown> | undefined;
  const schema = tool?.input_schema;
  if (typeof tool?.name !== "string" || typeof tool.description !== "string" || typeof schema !== "object" || schema === null) {
    throw new Error("The dispatch metadata has no tool.");
  }
  const minutes = input.max_minutes;
  return {
    stack: typeof input.stack === "string" ? input.stack : "",
    handler: text("handler"),
    stage: text("stage"),
    instructions: text("instructions"),
    opening: text("opening"),
    ritual: typeof input.ritual === "string" ? input.ritual : "",
    tool: { name: tool.name, description: tool.description, inputSchema: schema as Record<string, unknown> },
    elevenlabsVoiceId: typeof input.elevenlabs_voice_id === "string" && input.elevenlabs_voice_id ? input.elevenlabs_voice_id : null,
    maxMinutes: typeof minutes === "number" && minutes > 0 ? minutes : DEFAULT_MAX_MINUTES,
  };
}
