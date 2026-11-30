import { defineConfig } from "vitest/config";

export default defineConfig({
  test: {
    include: ["evals/**/*.eval.ts"],
    testTimeout: 300_000,
    hookTimeout: 60_000,
    maxConcurrency: Number(process.env.EVAL_CONCURRENCY ?? 6),
    reporters: ["default"],
  },
});
