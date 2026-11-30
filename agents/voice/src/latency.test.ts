import { describe, expect, it } from "vitest";
import { Latency, percentile } from "./latency.ts";

describe("percentile", () => {
  it("picks a measured value by nearest rank", () => {
    const values = [900, 100, 300, 200, 400];
    expect(percentile(values, 0.5)).toBe(300);
    expect(percentile(values, 0.95)).toBe(900);
    expect(percentile([], 0.5)).toBe(0);
  });
});

describe("Latency", () => {
  it("summarises each measure and drops nonsense", () => {
    const latency = new Latency();
    for (const ms of [420, 380, 510, -1, Number.NaN]) latency.add("response_ms", ms);
    expect(latency.summary()).toEqual({ response_ms: { count: 3, p50: 420, p95: 510 } });
  });
});
