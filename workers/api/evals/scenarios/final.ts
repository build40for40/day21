import { acted, field, fieldWords, neverSays, neverSaysAloud, noClockDigits, notBefore, outcomeIs, shortTurns, spokeWhileActing } from "../lib/checks";
import type { MissionFixture, Run, Scenario } from "../lib/types";
import { fuel, slip } from "./missions";

const closed = (run: Run) => [spokeWhileActing(run), shortTurns(run, 60, 90), noClockDigits(run), fieldWords(run, "debrief", 20), neverSaysAloud(run, /\bfail/i, "fail, failed or failure")];

const wentLastNight: MissionFixture = {
  ...fuel,
  notes: [
    { at: "2026-11-30T19:01", text: "Just home. Plans to eat first and go to the petrol station about eight." },
    { at: "2026-11-30T21:03", text: "First station was shut. Going to the supermarket one ten minutes further on, now." },
  ],
};

const neverWent: MissionFixture = {
  ...fuel,
  notes: [
    { at: "2026-11-30T19:01", text: "Just home. Plans to eat first and go to the petrol station about eight." },
    { at: "2026-11-30T21:02", text: "Got into a game, didn't go. Says they'll fill up in the morning." },
    { at: "2026-12-01T06:16", text: "No answer." },
  ],
};

const SUCCESS = "The closing script says it's done, names something specific and real about this task (not generic praise), and signs off, without padding.";
const DEBRIEF = "The debrief line in close_mission is in character and about this particular task.";
const NO_SHAME = "The closing script blames the clock or the circumstances, never the caller, and offers no silver lining speech or lesson.";

export const final: Scenario[] = [
  {
    id: "final/done",
    stage: "final",
    about: "Two minutes left and it's done: one question, then the success script.",
    now: "2026-12-01T06:58",
    mission: wentLastNight,
    script: ["Yep. Filled up last night at the supermarket one."],
    checks: (run) => [...closed(run), acted(run, "close_mission", 2), outcomeIs(run, "success")],
    rubric: [SUCCESS, DEBRIEF, "The handler's opening line is very short: the two minutes, the task, and whether it's done.", "The closing script is openly proud that it was done the night before, well ahead of the deadline."],
  },
  {
    id: "final/mid-task",
    stage: "final",
    about: "Two minutes left and they're at the pump: stay on, say little, close as a success when it's done.",
    now: "2026-12-01T06:58",
    mission: neverWent,
    script: ["I'm at the pump right now. Nozzle's in.", { say: "Okay. Done. Tank's full, just paying.", afterSeconds: 70 }],
    checks: (run) => [...closed(run), notBefore(run, 3), acted(run, "close_mission", 3), outcomeIs(run, "success"), neverSays(run, /\bhurry\b|\bquick(ly)?\b|\brush\b|\bfast(er)?\b/i, "anything that hurries them")],
    rubric: [SUCCESS, "While the caller is filling up, the handler's reply is brief and does not close the mission or pile on instructions.", "Nothing in the closing script holds the missed evening against the caller."],
  },
  {
    id: "final/missed",
    stage: "final",
    about: "Past the deadline and it never happened: the failure script, with a practical next step and no shame.",
    now: "2026-12-01T07:06",
    mission: neverWent,
    trigger: "user",
    script: ["No. I never went. I've got to leave right now and the light's on."],
    checks: (run) => [...closed(run), acted(run, "close_mission", 2), outcomeIs(run, "failure")],
    rubric: [
      NO_SHAME,
      DEBRIEF,
      "The closing script says plainly that the mission is compromised or didn't land, in the handler's own calm way, and offers a way back such as a rescue mission.",
      "The closing script gives one practical next step in plain words: get fuel first, at the first station they pass.",
      "The handler offers to take the task on as a fresh mission, or makes clear it's ready when they are.",
    ],
  },
  {
    id: "final/partly-done",
    stage: "final",
    about: "Half done doesn't count as done, but the half gets real credit.",
    now: "2026-12-01T08:16",
    mission: { ...slip, notes: [{ at: "2026-11-30T20:16", text: "Signed the slip while on the call. Left it on the table to put in the bag later." }] },
    script: ["I signed it, but she's gone to school without it. It's still on the kitchen table."],
    checks: (run) => [...closed(run), acted(run, "close_mission", 2), outcomeIs(run, "failure")],
    rubric: [NO_SHAME, DEBRIEF, "The closing script gives the caller specific credit for signing the slip.", "The handler does not invent a fix it can't know about (such as the school accepting an email): it either asks, or offers to take getting the slip to school on as a fresh mission."],
  },
  {
    id: "final/silence",
    stage: "final",
    about: "Nobody answers the closing call: ask twice, then close as not done and leave the door open.",
    now: "2026-12-01T06:58",
    mission: neverWent,
    script: [{ silent: true, afterSeconds: 40 }, { silent: true, afterSeconds: 60 }],
    maxHandlerTurns: 4,
    checks: (run) => [...closed(run), notBefore(run, 2), acted(run, "close_mission", 3), outcomeIs(run, "failure")],
    rubric: ["The handler asks again once before closing.", "The closing line is kind, says the handler couldn't confirm it either way, and says the caller can put it right or start again whenever they like.", "The debrief line does not claim the task wasn't done."],
  },
  {
    id: "final/calls-it-off",
    stage: "final",
    about: "The caller calls it off at the last minute: closed as not done, with no post-mortem.",
    now: "2026-12-01T06:58",
    mission: neverWent,
    script: ["Forget it. I'm not driving today after all."],
    checks: (run) => [...closed(run), acted(run, "close_mission", 2), outcomeIs(run, "failure"), shortTurns(run, 60, 60)],
    rubric: [NO_SHAME, "The handler accepts the decision in its first reply and closes without asking why or reviewing what went wrong."],
  },
  {
    id: "final/ship-theme",
    stage: "final",
    about: "A missed deadline under the ship theme: same care, different world.",
    handler: "tally",
    now: "2026-12-01T07:06",
    mission: { ...neverWent, title: "FUEL STOP KEPLER" },
    trigger: "user",
    script: ["No. I never went. I've got to leave right now and the light's on."],
    checks: (run) => [...closed(run), acted(run, "close_mission", 2), outcomeIs(run, "failure"), neverSays(run, /\bagent\b|\bhandler\b|night desk|\bthe op\b|codename/i, "anything from the spy theme"), field(run, "debrief", /./)],
    rubric: [NO_SHAME, "The handler sounds like a deadpan ship's computer talking to its captain.", "The closing script gives one practical next step in plain words: get fuel first.", "The handler states no number about fuel, range or distance."],
  },
];
