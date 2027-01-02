import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { FILE, changeFaults, faults, isAbove, projectVersions, releaseFaults } from './check-whats-new.mjs';

const words = (text) => ({ en: text, es: text });
const small = (id) => ({ id, kind: 'small', title: words(id) });
const notes = (...versions) => ({ versions: versions.map(([version, ...ids]) => ({ version, date: '2027-01', changes: ids.map(small) })) });
const pull = (rest) => changeFaults({
  files: ['Compound/Core/Today/TodayView.swift'], body: '', before: notes(['1.4.0', 'a']), after: notes(['1.4.0', 'a']), releasedVersion: '1.3.0', ...rest,
});

test('the file in the app is in order', () => {
  assert.deepEqual(faults(JSON.parse(readFileSync(new URL(`../${FILE}`, import.meta.url), 'utf8'))), []);
});

test('versions compare by number, not by letter', () => {
  assert.ok(isAbove('1.10.0', '1.9.9'));
  assert.ok(!isAbove('1.4.0', '1.4.0'));
});

test('missing Spanish, a repeated id, a wrong order and a long title are found', () => {
  const bad = notes(['1.3.0', 'a'], ['1.4.0', 'a', 'b', 'x'.repeat(65)]);
  delete bad.versions[1].changes[1].title.es;
  const found = faults(bad).join('\n');
  for (const part of ['newest goes first', 'id of its own', 'in Spanish', 'over 64 letters']) assert.match(found, new RegExp(part));
});

test('a big change needs its words and its picture', () => {
  const bad = notes(['1.4.0', 'a']);
  bad.versions[0].changes[0].kind = 'big';
  assert.equal(faults(bad).length, 5);
});

test('an app change needs a line', () => {
  assert.equal(pull({}).length, 1);
  assert.deepEqual(pull({ after: notes(['1.4.0', 'a', 'b']) }), []);
});

test('a change to the server, the docs or only the notes needs none', () => {
  assert.deepEqual(pull({ files: ['functions/index.js', 'docs/a.md', FILE] }), []);
});

test('a line in a version that is out does not count', () => {
  assert.match(pull({ after: notes(['1.4.0', 'a', 'b']), releasedVersion: '1.4.0' })[0], /already out/);
  assert.deepEqual(pull({ after: notes(['1.5.0', 'b'], ['1.4.0', 'a']), releasedVersion: '1.4.0' }), []);
});

test('the description can say there is nothing to tell, with a reason', () => {
  assert.deepEqual(pull({ body: 'Fixes.\n\n**What\'s New: none**, only tests changed' }), []);
  assert.equal(pull({ body: 'What\'s New: none' }).length, 1);
});

test('a release needs a higher version with its own notes', () => {
  const release = (version, released, ...rest) => releaseFaults({ notes: notes(...rest), versions: [version], releasedVersion: released });
  assert.deepEqual(release('1.4.0', '1.3.0', ['1.4.0']), []);
  assert.match(release('1.3.0', '1.3.0', ['1.3.0'])[0], /Raise it/);
  assert.match(release('1.4.1', '1.4.0', ['1.4.0'])[0], /starts at 1.4.0/);
  assert.deepEqual(projectVersions('MARKETING_VERSION = 1.0;\nMARKETING_VERSION = 1.4.0;\nMARKETING_VERSION = 1.4.0;'), ['1.4.0']);
});
