/** The day at noon, so that a flight doesn't move it to the one beside it. */
export const birthday = (day: Date): Date => new Date(day.getFullYear(), day.getMonth(), day.getDate(), 12);
