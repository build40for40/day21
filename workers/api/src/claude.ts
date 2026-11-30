import Anthropic from "@anthropic-ai/sdk";

export const MODEL = "claude-sonnet-5-5";

export function createClient(apiKey: string, timeout = 60_000): Anthropic {
  return new Anthropic({
    apiKey,
    maxRetries: 1,
    timeout,
    fetch: (input, init) => fetch(input, init),
  });
}

/** Thinking off where the model allows it, for the fastest spoken reply. */
export function thinkingFor(model: string): Anthropic.ThinkingConfigParam | undefined {
  if (model.startsWith("claude-sonnet-5-5")) return { type: "between_tools" };
  if (model.startsWith("claude-haiku-5-5")) return { type: "disabled" };
  return undefined;
}
