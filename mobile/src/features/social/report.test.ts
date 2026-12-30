import { noteLimit, reportProblem } from './report';

it('needs a reason, and a note only for Other', () => {
  expect(reportProblem(undefined, 'Rude')).toBe('noReason');
  expect(reportProblem('spam', '')).toBeUndefined();
  expect(reportProblem('other', '  ')).toBe('noNote');
  expect(reportProblem('other', 'Rude')).toBeUndefined();
});

it('takes a note as long as the rules do, without the space around it', () => {
  expect(reportProblem('spam', ` ${'a'.repeat(noteLimit)} `)).toBeUndefined();
  expect(reportProblem('spam', 'a'.repeat(noteLimit + 1))).toBe('noteTooLong');
});
