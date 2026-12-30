import { execFileSync } from 'node:child_process';
import { appendFileSync, readFileSync } from 'node:fs';

import { listFiles, nativeKey } from './native-key.ts';
import { changedStrings, choose, scenariosIn } from './screens.ts';

/**
 * Tells .github/workflows/mobile.yml what the Mac has to do: `key`, what the native app is kept under, and
 * `scenarios`, the screens to photograph. Run in `mobile/` on a merge commit, whose first parent is the base:
 *
 *   XCODE=27.2 node scripts/plan.ts
 */
const git = (...args: string[]) => execFileSync('git', args, { encoding: 'utf8', maxBuffer: 64 * 1024 * 1024 });
const before = (path: string) => {
  try {
    return git('show', `HEAD^1:./${path}`);
  } catch {
    return undefined;
  }
};
const xcode = process.env['XCODE'];
if (!xcode) throw new Error('XCODE is the version of Xcode the workflow builds with.');

const changed = git('diff', '--name-only', '--relative', 'HEAD^1', 'HEAD').split('\n').filter(Boolean);
const shared = git('diff', '--name-only', 'HEAD^1', 'HEAD', '--', ':/maths', ':/contracts').split('\n').filter(Boolean).map((path) => `../${path}`);
const strings = changed.filter((path) => /^src\/l10n\/.*\.json$/.test(path)).flatMap((path) => changedStrings(before(path) ?? '{}', readFileSync(path, 'utf8')));
const list = 'src/sample/scenario.ts';
const old = scenariosIn(before(list) ?? '');
const added = scenariosIn(readFileSync(list, 'utf8')).filter((scenario) => !old.includes(scenario));

const { photographed, left } = choose('.', [...changed, ...shared], { added, strings });
const outputs = `key=${nativeKey(listFiles(), xcode)}\nscenarios=${photographed.join(' ')}\n`;
process.stdout.write(`${outputs}left out: ${left.join(' ')}\n`);
if (process.env['GITHUB_OUTPUT']) appendFileSync(process.env['GITHUB_OUTPUT'], outputs);
if (process.env['GITHUB_STEP_SUMMARY']) {
  const names = (each: string[]) => each.map((name) => `\`${name}\``).join(', ');
  appendFileSync(process.env['GITHUB_STEP_SUMMARY'], [
    '### Screens to photograph',
    photographed.length ? names(photographed) : 'None: nothing changed that a screen shows.',
    ...(left.length ? [`<details><summary>${left.length} more share code that changed, and were not photographed</summary>`, names(left), '</details>'] : []),
    'Add the label `on-a-mac` to photograph these, or `all-screens` for every screen, on iPhone and iPad.',
    '',
  ].join('\n\n'));
}
