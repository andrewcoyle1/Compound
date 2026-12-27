import { plainText, runsOf } from './markdown';

it('reads bold, italics, code and links', () => {
  expect(runsOf('Up **1.2 kg** in _four_ weeks, *about* `0.3` a [week](https://x.y).')).toEqual([
    { text: 'Up ' }, { text: '1.2 kg', isStrong: true }, { text: ' in ' }, { text: 'four', isEmphasized: true }, { text: ' weeks, ' }, { text: 'about', isEmphasized: true },
    { text: ' ' }, { text: '0.3' }, { text: ' a ' }, { text: 'week' }, { text: '.' },
  ]);
});

it('reads headings and bullets', () => {
  expect(runsOf('## This week\n- Bench\n  * Rows\n1. Rest')).toEqual([{ text: 'This week', isStrong: true }, { text: '\n•\u00A0Bench\n  •\u00A0Rows\n1. Rest' }]);
});

it('leaves what doesn’t pair up', () => {
  expect(plainText('3 * 8 at 60 * 0.9, get_steps and **open')).toBe('3 * 8 at 60 * 0.9, get_steps and **open');
});

it('closes a bold stretch still being written', () => {
  expect(runsOf('Up **1.2', true)).toEqual([{ text: 'Up ' }, { text: '1.2', isStrong: true }]);
  expect(plainText('Up')).toBe('Up');
  expect(runsOf('Up **', true).map(({ text }) => text).join('')).toBe('Up ');
});
