#!/usr/bin/env node
// Checks Compound/SupportingFiles/Resources/WhatsNew.json, which tells people what changed in the app.
//
//   node scripts/check-whats-new.mjs                 the file by itself
//   node scripts/check-whats-new.mjs change <base>   a pull request: an app change adds its line, to a version that
//                                                    isn't out yet. `PR_BODY` may say "What's New: none, <why>" instead
//   node scripts/check-whats-new.mjs release         a pull request into main: the version went up and has its notes
//
// `<base>` is what the pull request goes into. Both need origin/main fetched. Rules: docs/specs/swiftui/whats-new.md.
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';

export const FILE = 'Compound/SupportingFiles/Resources/WhatsNew.json';
const PROJECT = 'Compound.xcodeproj/project.pbxproj';
const APP = /^(Compound|WorkoutSessionActivity|Shared)\//;
const KINDS = ['big', 'small', 'fix'];
const OPENS = ['add-widget', 'social'];
const PICTURE = /^(exercise|symbol|drawing):.+/;
/** The longest title and detail that fit the sheet, and the longest banner line. */
const LONGEST = { short: 44, title: 64, detail: 90 };

const parts = (version) => version.split('.').map(Number);
export const isAbove = (one, other) => {
  const [a, b] = [parts(one), parts(other)];
  for (let i = 0; i < 3; i += 1) if (a[i] !== b[i]) return a[i] > b[i];
  return false;
};

/** What is wrong with the file, in words. */
export function faults(notes) {
  const found = [];
  const ids = new Set();
  let newer;
  for (const { version, date, changes } of notes.versions ?? []) {
    if (!/^\d+\.\d+\.\d+$/.test(version ?? '')) found.push(`"${version}" is not a version like 1.4.0.`);
    else if (newer && !isAbove(newer, version)) found.push(`${version} is under ${newer}: the newest goes first.`);
    newer = version;
    if (!/^\d{4}-(0[1-9]|1[0-2])$/.test(date ?? '')) found.push(`${version} needs a date like 2027-01.`);
    if (!Array.isArray(changes)) { found.push(`${version} needs "changes", empty when there is nothing to announce.`); continue; }
    for (const change of changes) {
      const name = `${version}, "${change.id}"`;
      if (!change.id || ids.has(change.id)) found.push(`${name} needs an id of its own.`);
      ids.add(change.id);
      if (!KINDS.includes(change.kind)) found.push(`${name}: kind is one of ${KINDS.join(', ')}.`);
      for (const field of change.kind === 'big' ? ['short', 'title', 'detail'] : ['title']) {
        for (const language of ['en', 'es']) {
          const words = change[field]?.[language]?.trim();
          if (!words) found.push(`${name} has no ${field} in ${language === 'en' ? 'English' : 'Spanish'}.`);
          else if (words.length > LONGEST[field]) found.push(`${name}: the ${field} in "${language}" is over ${LONGEST[field]} letters.`);
        }
      }
      if (change.kind === 'big' && !PICTURE.test(change.picture ?? '')) found.push(`${name} needs a picture: exercise:, symbol: or drawing:.`);
      if (change.opens && !OPENS.includes(change.opens)) found.push(`${name}: opens is one of ${OPENS.join(', ')}.`);
    }
  }
  if (!newer) found.push('There are no versions.');
  return found;
}

/** The app's own version: the highest, because the test targets stay at 1.0. */
export function projectVersions(project) {
  return [...new Set([...project.matchAll(/MARKETING_VERSION = (\d+\.\d+\.\d+);/g)].map((match) => match[1]))];
}

const changeText = (change) => JSON.stringify(change);

/** `before` and `after` are the notes on each side of the pull request. */
export function changeFaults({ files, body, before, after, releasedVersion }) {
  if (!files.some((file) => APP.test(file) && file !== FILE)) return [];
  const known = new Set((before?.versions ?? []).flatMap((version) => version.changes.map(changeText)));
  const added = after.versions.flatMap((version) => version.changes
    .filter((change) => !known.has(changeText(change))).map(() => version.version));
  if (added.some((version) => isAbove(version, releasedVersion))) return [];
  if (added.length > 0) {
    return [`The line was added to a version that is already out (${releasedVersion}). Put a new version above it in ${FILE}, `
      + 'and raise MARKETING_VERSION to match.'];
  }
  if (/^\W*what['’]s new:\W*none\b\W*\w+/im.test(body ?? '')) return [];
  return [`This changes the app and adds nothing to ${FILE}. Add a line for it, or, when nobody using the app could notice, `
    + 'write "What\'s New: none, <why>" in the pull request\'s description.'];
}

export function releaseFaults({ notes, versions, releasedVersion }) {
  if (versions.length !== 1) return [`The app and its extension have different versions: ${versions.join(', ')}.`];
  const [version] = versions;
  if (!isAbove(version, releasedVersion)) return [`MARKETING_VERSION is ${version}, and ${releasedVersion} is already out. Raise it.`];
  if (notes.versions[0]?.version !== version) {
    return [`${FILE} starts at ${notes.versions[0]?.version}, and this release is ${version}. Add it, with "changes": [] when there `
      + 'is nothing to announce.'];
  }
  return [];
}

function main([mode, base]) {
  const git = (...args) => execFileSync('git', args, { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'], maxBuffer: 1 << 28 });
  const at = (ref, path) => { try { return git('show', `${ref}:${path}`); } catch { return null; } };
  const notes = JSON.parse(readFileSync(FILE, 'utf8'));
  const found = faults(notes);
  if (found.length === 0 && mode) {
    const released = projectVersions(git('show', `origin/main:${PROJECT}`)).sort((a, b) => (isAbove(a, b) ? -1 : 1))[0];
    if (mode === 'release') {
      found.push(...releaseFaults({ notes, versions: projectVersions(readFileSync(PROJECT, 'utf8')), releasedVersion: released }));
    } else {
      const start = git('merge-base', base, 'HEAD').trim();
      const before = at(start, FILE);
      found.push(...changeFaults({
        files: git('diff', '--name-only', start, 'HEAD').split('\n'), body: process.env.PR_BODY,
        before: before && JSON.parse(before), after: notes, releasedVersion: released,
      }));
    }
  }
  for (const fault of found) console.error(`::error file=${FILE}::${fault}`);
  if (found.length > 0) process.exit(1);
  console.log('What\'s New is in order.');
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? '').href) main(process.argv.slice(2));
