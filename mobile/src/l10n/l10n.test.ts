import { execFileSync } from 'node:child_process';
import { join } from 'node:path';

import { type MessageKey, catalogs, formatNumber, t, translator } from '.';
import flutterEn from './flutter.en.json';
import { formatMessage } from './message';
import ownEn from './own.en.json';

/** A `{` straight after a word opens a plural's branch, as in `other{weeks}`. */
const placeholders = (message: string) => [...new Set([...message.matchAll(/(?<!\w)\{(\w+)[,}]/g)].map((match) => match[1]))].sort();
const keys = Object.keys(catalogs.en) as MessageKey[];

it("matches the Flutter app's catalog", () => {
  execFileSync('node', [join(__dirname, '../../../scripts/mobile-strings.mjs'), '--check']);
});

it("adds no message the Flutter app's catalog already names", () => {
  expect(Object.keys(ownEn).filter((key) => key in flutterEn)).toEqual([]);
});

it('has every message in both languages, with the same placeholders', () => {
  expect(Object.keys(catalogs.es).sort()).toEqual([...keys].sort());
  expect(keys.filter((key) => `${placeholders(catalogs.en[key])}` !== `${placeholders(catalogs.es[key])}`)).toEqual([]);
});

it('formats every message in both languages', () => {
  for (const messages of Object.values(catalogs)) {
    for (const key of keys) {
      const names = placeholders(messages[key]);
      for (const value of [0, 1, 2]) {
        const text = formatMessage(messages[key], Object.fromEntries(names.map((name) => [name, value])));
        expect(text).not.toMatch(/[{}]/);
      }
    }
  }
});

it('chooses the branch a count or a word needs', () => {
  expect([0, 1, 2].map((weeks) => t('streakWeeks', { weeks }))).toEqual(['0 weeks', '1 week', '2 weeks']);
  expect(translator('es')('streakWeeks', { weeks: 1 })).toBe('1 semana');
  expect(formatMessage('{n, plural, =0{none} one{{n} set of {name}} other{{n} sets}}', { n: 1, name: 'rows' })).toBe('1 set of rows');
  expect(formatMessage("{o, select, one{st} other{th}} isn't #1", { o: 'four' })).toBe("th isn't #1");
});

it('refuses a missing value and a malformed message', () => {
  expect(() => formatMessage('{name}')).toThrow('No value for {name}');
  expect(() => formatMessage('{n, plural, other{x}', { n: 1 })).toThrow();
  expect(() => formatMessage('a } b')).toThrow('Unexpected }');
  expect(() => formatMessage('{n, number}', { n: 1 })).toThrow('Unknown format');
});

it('groups thousands and drops the decimals it is not asked for', () => {
  expect([formatNumber(1420), formatNumber(82.45, 1), formatNumber(80, 1)]).toEqual(['1,420', '82.5', '80']);
});
