/** Why a program file can't be imported (`program_sheet.dart`). A `row` is the sheet's own, counted from 1. */
export type ImportProblem =
  | { kind: 'unreadable' | 'noHeader' | 'noExercises' }
  | { kind: 'workingSets'; row: number }
  | { kind: 'daysDiffer'; week: string; row: number }
  | { kind: 'exercisesDiffer'; week: string; day: string; row: number };

export class ImportError extends Error {
  constructor(readonly problem: ImportProblem) {
    super(`Could not import a program: ${problem.kind}`);
  }
}
