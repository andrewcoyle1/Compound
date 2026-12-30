/** The Firestore contract's JSON, as in contracts/firestore, to Firestore values: `$timestamp` is a date, and `$double` a NaN or an infinity (`tagged_json.dart`). */
export function fromTagged(value: unknown): unknown {
  if (Array.isArray(value)) return value.map(fromTagged);
  if (typeof value !== 'object' || value === null) return value;
  if ('$timestamp' in value) return new Date(value.$timestamp as string);
  if ('$double' in value) return Number(value.$double);
  return Object.fromEntries(Object.entries(value).map(([key, element]) => [key, fromTagged(element)]));
}
