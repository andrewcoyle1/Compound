/** Rounds half away from zero, as Swift and Dart do, where `Math.round` rounds half up. */
export function roundHalfAway(value: number): number {
  return Math.sign(value) * Math.round(Math.abs(value));
}

/** `value` held to `low`–`high`, or `whenNotFinite` for a value that is not a number. */
export function clamp(value: number, low: number, high: number, whenNotFinite: number): number {
  return Number.isFinite(value) ? Math.min(Math.max(value, low), high) : whenNotFinite;
}

export function mean(values: readonly number[]): number {
  return values.reduce((a, b) => a + b, 0) / values.length;
}

/** The middle of `values`, or `null` when there are none. */
export function median(values: readonly number[]): number | null {
  if (values.length === 0) return null;
  const sorted = [...values].sort((a, b) => a - b);
  const mid = Math.floor(sorted.length / 2);
  return sorted.length % 2 === 1 ? sorted[mid]! : (sorted[mid - 1]! + sorted[mid]!) / 2;
}
