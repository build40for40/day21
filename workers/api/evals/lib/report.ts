import { mkdirSync, writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { transcript } from "./run";
import type { Check, Run } from "./types";

export interface Graded {
  id: string;
  about: string;
  rep: number;
  run?: Run;
  checks: Check[];
  judged: Check[];
  /** The harness or the API fell over: not a verdict on the prompts. */
  error?: string;
}

const stamp = new Date().toISOString().replace(/[:.]/g, "-").slice(0, 19);
export const outDir = fileURLToPath(new URL(`../results/${stamp}/`, import.meta.url));

const mark = (check: Check) => `- ${check.pass ? "PASS" : "**FAIL**"} ${check.name}${check.detail ? `\n  - ${check.detail}` : ""}`;

function page(graded: Graded): string {
  const run = graded.run;
  const parts = [`# ${graded.id}${graded.rep ? ` (rep ${graded.rep + 1})` : ""}`, graded.about];
  if (graded.error) parts.push(`## Harness error\n\n${graded.error}`);
  if (run) {
    parts.push(`## Context the handler had\n\n\`\`\`\n${run.briefing}\n\`\`\``, `## Call\n\n\`\`\`\n${transcript(run.followUp ?? run)}\n\`\`\``);
    if (run.event) parts.push(`## What the app received\n\n\`\`\`json\n${JSON.stringify(run.event, null, 2)}\n\`\`\``);
    if (run.followUp?.event) parts.push(`## What the app received from the final stage\n\n\`\`\`json\n${JSON.stringify(run.followUp.event, null, 2)}\n\`\`\``);
  }
  parts.push(`## Hard checks\n\n${graded.checks.map(mark).join("\n") || "None."}`, `## Judged\n\n${graded.judged.map(mark).join("\n") || "None."}`);
  return `${parts.join("\n\n")}\n`;
}

export function writePage(graded: Graded): void {
  mkdirSync(outDir, { recursive: true });
  writeFileSync(`${outDir}${graded.id.replace(/\//g, "__")}${graded.rep ? `-${graded.rep + 1}` : ""}.md`, page(graded));
}

export function writeSummary(all: Graded[]): string {
  const sorted = [...all].sort((a, b) => a.id.localeCompare(b.id) || a.rep - b.rep);
  const scored = sorted.filter((g) => !g.error);
  const failed = (g: Graded) => [...g.checks, ...g.judged].filter((c) => !c.pass);
  const clean = scored.filter((g) => failed(g).length === 0).length;
  const tokens = scored.reduce((sum, g) => sum + (g.run?.usage.input ?? 0) + (g.run?.usage.output ?? 0), 0);
  const rows = sorted.map((g) => {
    const fails = failed(g);
    const status = g.error ? "ERROR" : fails.length ? "FAIL" : "pass";
    const turns = g.run ? g.run.turns.filter((t) => t.role === "handler").length : 0;
    return `| ${g.id}${g.rep ? ` #${g.rep + 1}` : ""} | ${status} | ${g.checks.filter((c) => c.pass).length}/${g.checks.length} | ${g.judged.filter((c) => c.pass).length}/${g.judged.length} | ${turns} | ${g.error ?? fails.map((c) => c.name).join("; ")} |`;
  });
  const summary = [
    `# Eval run ${stamp}`,
    `${clean} of ${scored.length} calls passed everything. ${sorted.length - scored.length} harness errors. About ${Math.round(tokens / 1000)}k tokens through the handler.`,
    "| Scenario | Result | Hard checks | Judged | Handler turns | What failed |",
    "| --- | --- | --- | --- | --- | --- |",
    ...rows,
  ].join("\n");
  mkdirSync(outDir, { recursive: true });
  writeFileSync(`${outDir}summary.md`, `${summary}\n`);
  writeFileSync(`${outDir}results.json`, JSON.stringify(sorted.map(({ run, ...rest }) => ({ ...rest, turns: run?.followUp?.turns ?? run?.turns, event: run?.event, raw: run?.raw, usage: run?.usage })), null, 2));
  return summary;
}
