import { afterAll, describe, expect, it } from "vitest";
import { cuesKnown } from "./lib/checks";
import { judge } from "./lib/judge";
import { outDir, writePage, writeSummary, type Graded } from "./lib/report";
import { play } from "./lib/run";
import type { Scenario } from "./lib/types";
import { capture } from "./scenarios/capture";
import { checkIn } from "./scenarios/check-in";
import { final } from "./scenarios/final";

const REPS = Number(process.env.EVAL_REPS ?? 1);
const all: Graded[] = [];

function suite(name: string, scenarios: Scenario[]) {
  describe.concurrent(name, () => {
    for (const scenario of scenarios) {
      for (let rep = 0; rep < REPS; rep++) {
        it.concurrent(`${scenario.id}${rep ? ` #${rep + 1}` : ""}`, async () => {
          const graded: Graded = { id: scenario.id, about: scenario.about, rep, checks: [], judged: [] };
          all.push(graded);
          try {
            const run = (graded.run = await play(scenario));
            graded.checks = [...scenario.checks(run), cuesKnown(run)];
            graded.judged = await judge(run.followUp ? { ...run.followUp, scenario, briefing: run.briefing } : run);
          } catch (e) {
            graded.error = e instanceof Error ? e.message : String(e);
            throw e;
          } finally {
            writePage(graded);
          }
          const failed = [...graded.checks, ...graded.judged].filter((c) => !c.pass).map((c) => `${c.name}${c.detail ? ` (${c.detail})` : ""}`);
          expect(failed, `see ${outDir}`).toEqual([]);
        });
      }
    }
  });
}

suite("capture", capture);
suite("check-in", checkIn);
suite("final", final);

afterAll(() => {
  console.log(`\n${writeSummary(all)}\n\nTranscripts: ${outDir}`);
});
