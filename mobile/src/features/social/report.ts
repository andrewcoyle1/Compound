import type { Report } from '@/models/social';

/** What the rules accept, counted as JavaScript counts. */
export const noteLimit = 500;

export type ReportProblem = 'noReason' | 'noNote' | 'noteTooLong';

/** Why a report can't be sent as it is (`ReportCubit.problem`). */
export function reportProblem(reason: Report['reason'] | undefined, note: string): ReportProblem | undefined {
  if (!reason) return 'noReason';
  const length = note.trim().length;
  if (reason === 'other' && length === 0) return 'noNote';
  return length > noteLimit ? 'noteTooLong' : undefined;
}
