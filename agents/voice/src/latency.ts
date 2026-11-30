/** Collects how long things took on one call, for the p50 and p95 in the closing log line. */
export class Latency {
  private readonly samples = new Map<string, number[]>();

  add(name: string, ms: number): void {
    if (!Number.isFinite(ms) || ms < 0) return;
    const list = this.samples.get(name) ?? [];
    list.push(ms);
    this.samples.set(name, list);
  }

  summary(): Record<string, { count: number; p50: number; p95: number }> {
    const out: Record<string, { count: number; p50: number; p95: number }> = {};
    for (const [name, list] of this.samples) {
      out[name] = { count: list.length, p50: percentile(list, 0.5), p95: percentile(list, 0.95) };
    }
    return out;
  }
}

/** Nearest rank, so a percentile is always a value that was really measured. */
export function percentile(values: readonly number[], p: number): number {
  if (!values.length) return 0;
  const sorted = [...values].sort((a, b) => a - b);
  return Math.round(sorted[Math.min(sorted.length - 1, Math.max(0, Math.ceil(p * sorted.length) - 1))]);
}
