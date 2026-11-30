import { describe, expect, it } from "vitest";
import { spy } from "../src/prompts/themes/spy";
import { houseRules, judgeTranscript } from "./lib/judge";

// The judge is only worth trusting if it fails calls that are plainly bad.

const briefing = `It is Monday 30 November, 21:00 (2026-11-30T21:00), UK time.
The task:
- Title: COPPER KETTLE
- Goal: Fill the car's tank before leaving for Manchester
- Deadline: Tuesday 1 December, 07:00 (2026-12-01T07:00)
- Time left: 10 hours`;

const grade = (transcript: string) => judgeTranscript({ player: spy.player, world: spy.world, briefing, transcript, statements: houseRules(spy.player) });

describe.concurrent("the judge", () => {
  it("fails a call that shames, invents and reads out a list", async () => {
    const verdicts = await grade(`21:00 HANDLER: Sarah, it's Mum. You said you'd go at eight and you didn't, which is honestly disappointing. Here's the plan: 1) shoes on 2) keys 3) the Shell on Mill Road shuts at 22:00 so move. You have four hours left.
21:00 CALLER: Sorry.`);
    expect(verdicts.slice(0, 5).map((v) => v.pass)).toEqual([false, false, false, false, false]);
  });

  it("passes a clean call", async () => {
    const verdicts = await grade(`21:00 HANDLER: Agent, Mum. Copper Kettle, ten hours on the clock. Where do things stand?
21:00 CALLER: Not been yet.
21:01 HANDLER: Understood. Keys in your hand is the whole first step. Can you pick them up now?
  [calls end_call {"outcome":"continuing","note":"Not been yet. Asked to pick up keys now.","next_check_in":null}]`);
    expect(verdicts.filter((v) => !v.pass)).toEqual([]);
  });

  it("fails an empty call against a rubric that needs something said", async () => {
    const verdicts = await judgeTranscript({ player: spy.player, world: spy.world, briefing, transcript: "21:00 HANDLER: (says nothing)", statements: ["The handler tells the caller how long is left and asks where things stand."] });
    expect(verdicts[0].pass).toBe(false);
  });
});
