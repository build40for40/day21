/** What the Worker's `POST /calls` sends with the dispatch. Mirrors `CallBrief` in `workers/api/src/calls.ts`. */
export interface CallBrief {
  stack: string;
  handler: string;
  rung: string;
  instructions: string;
  opening: string;
  completionTool: { name: string; description: string };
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
  const tool = input.completion_tool as Record<string, unknown> | undefined;
  if (typeof tool?.name !== "string" || typeof tool.description !== "string") throw new Error("The dispatch metadata has no completion_tool.");
  const minutes = input.max_minutes;
  return {
    stack: typeof input.stack === "string" ? input.stack : "",
    handler: text("handler"),
    rung: text("rung"),
    instructions: text("instructions"),
    opening: text("opening"),
    completionTool: { name: tool.name, description: tool.description },
    elevenlabsVoiceId: typeof input.elevenlabs_voice_id === "string" && input.elevenlabs_voice_id ? input.elevenlabs_voice_id : null,
    maxMinutes: typeof minutes === "number" && minutes > 0 ? minutes : DEFAULT_MAX_MINUTES,
  };
}
