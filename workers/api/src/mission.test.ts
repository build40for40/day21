import { describe, expect, it } from "vitest";
import { ToolInputError, toCallEnd, toFiledMission, toMissionClose } from "./mission";

const now = new Date("2026-11-30T12:00:00.000Z");
const checkIn = (time: string, day = "today") => ({ day, time, line: "Pick up.", purpose: "Ask." });
const filed = { title: "silver kite", goal: "Pick up Maya", deadline_day: "today", deadline_time: "16:00", check_ins: [] as unknown[] };

describe("toFiledMission", () => {
  it("holds the deadline inside the next 24 hours", () => {
    expect(toFiledMission({ ...filed, deadline_day: "24_hours_from_now", deadline_time: "" }, now).deadline).toBe("2026-12-01T12:00:00.000Z");
    expect(toFiledMission({ ...filed, deadline_day: "tomorrow", deadline_time: "18:00" }, now).deadline).toBe("2026-12-01T12:00:00.000Z");
    expect(toFiledMission({ ...filed, deadline_day: "tomorrow", deadline_time: "7:00" }, now).deadline).toBe("2026-12-01T07:00:00.000Z");
  });

  it("reads a clock time that has gone today as tomorrow's", () => {
    expect(toFiledMission({ ...filed, deadline_time: "07:00" }, now).deadline).toBe("2026-12-01T07:00:00.000Z");
  });

  it("drops check-ins in the past, on top of each other or inside the closing window, and sorts the rest", () => {
    const mission = toFiledMission({ ...filed, check_ins: [checkIn("15:58"), checkIn("15:00"), checkIn("11:00"), checkIn("15:01"), checkIn("13:00"), checkIn("09:00", "tomorrow"), checkIn("nonsense"), "x"] }, now);
    expect(mission.check_ins.map((c) => c.at)).toEqual(["2026-11-30T13:00:00.000Z", "2026-11-30T15:00:00.000Z"]);
  });

  it("carries the stakes and intel, and copes when they're missing", () => {
    expect(toFiledMission({ ...filed, stakes: " Charged forty pounds. ", intel: "Chat window first." }, now)).toMatchObject({ stakes: "Charged forty pounds.", intel: "Chat window first." });
    expect(toFiledMission(filed, now)).toMatchObject({ stakes: "", intel: "" });
  });

  it("refuses a mission with no title, goal or readable deadline", () => {
    expect(() => toFiledMission({ ...filed, goal: " " }, now)).toThrow(ToolInputError);
    expect(() => toFiledMission({ ...filed, deadline_time: "teatime" }, now)).toThrow(ToolInputError);
    expect(() => toFiledMission("nope", now)).toThrow(ToolInputError);
  });
});

describe("toCallEnd", () => {
  const deadline = new Date("2026-11-30T16:00:00.000Z");

  it("keeps an extra check-in only while the mission carries on and there's room before the closing call", () => {
    const end = (input: object) => toCallEnd({ outcome: "continuing", note: "n", next_check_in_day: "today", next_check_in_time: "", ...input }, now, deadline).next_check_in;
    expect(end({ next_check_in_time: "12:20" })).toBe("2026-11-30T12:20:00.000Z");
    expect(end({ next_check_in_time: "15:59" })).toBeNull();
    expect(end({ next_check_in_day: "none", next_check_in_time: "12:20" })).toBeNull();
    expect(end({ next_check_in_time: "11:00" })).toBeNull();
    expect(end({ outcome: "done", next_check_in_time: "12:20" })).toBeNull();
  });

  it("refuses an outcome it doesn't know", () => {
    expect(() => toCallEnd({ outcome: "victory" }, now, deadline)).toThrow(ToolInputError);
  });
});

describe("toMissionClose", () => {
  it("reads the outcome and the debrief line", () => {
    expect(toMissionClose({ outcome: "failure", debrief: " The clock won this one. " })).toEqual({ outcome: "failure", debrief: "The clock won this one." });
    expect(() => toMissionClose({ outcome: "draw" })).toThrow(ToolInputError);
  });

  it("keeps sound cues off the screen", () => {
    expect(toMissionClose({ outcome: "success", debrief: "File closed. Mum out. [[click]]" }).debrief).toBe("File closed. Mum out.");
  });
});
