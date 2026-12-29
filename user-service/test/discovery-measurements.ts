export function distribution(samples: number[], attempts: number) {
  const sorted = [...samples].sort((a, b) => a - b);
  const quantile = (q: number) => sorted[Math.ceil(q * sorted.length) - 1] ?? null;
  return {
    attempts,
    successes: sorted.length,
    errors: attempts - sorted.length,
    p50_ms: quantile(0.5),
    p95_ms: quantile(0.95),
  };
}
