import { describe, expect, it } from "vitest";
import { fromLondonWall, humanDuration, londonSpoken, londonWall } from "./time";

describe("UK time", () => {
  it("reads and writes wall clock times in winter and summer", () => {
    expect(londonWall(new Date("2026-11-30T16:00:00Z"))).toBe("2026-11-30T16:00");
    expect(londonWall(new Date("2026-07-01T15:00:00Z"))).toBe("2026-07-01T16:00");
    expect(fromLondonWall("2026-11-30T16:00")?.toISOString()).toBe("2026-11-30T16:00:00.000Z");
    expect(fromLondonWall("2026-07-01T16:00")?.toISOString()).toBe("2026-07-01T15:00:00.000Z");
    expect(fromLondonWall("teatime")).toBeNull();
  });

  it("says times and durations like a person", () => {
    expect(londonSpoken(new Date("2026-11-30T16:05:00Z"))).toBe("Monday 30 November, 16:05");
    expect(humanDuration(3 * 3_600_000 + 10 * 60_000)).toBe("3 hours 10 minutes");
    expect(humanDuration(60_000)).toBe("1 minute");
    expect(humanDuration(5_000)).toBe("under a minute");
  });
});
