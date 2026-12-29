import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';

/**
 * What the app built for the simulator is kept under in GitHub's cache (.github/workflows/mobile.yml). It is a hash of
 * every file in `mobile/` that could end up in the native half, so a changed one is always built. Anything not
 * known to be JavaScript, or not part of the app, counts as native: a new kind of file costs a build, never a stale one.
 */
const notNative = [
  /^src\/.*\.(ts|tsx|json)$/,
  /^assets\/(exercises|equipment)\//,
  /\.test\.tsx?$/,
  /^jest\./,
  /^(firebase\/)?README\.md$/,
  /^(metro\.config\.js|tsconfig\.json|\.env\.example|\.gitignore)$/,
  // simulator-app.sh, which builds it, counts.
  /^scripts\/(native-key|screens|plan)\.ts$/,
  /^scripts\/screenshots\.sh$/,
];

export const isNative = (path: string) => !notNative.some((pattern) => pattern.test(path));

/** `listing` is `git ls-files -s` from `mobile/`: each file's mode, content hash and path. */
export function nativeKey(listing: string, xcode: string) {
  const files = listing.split('\n').filter((line) => line && isNative(line.slice(line.indexOf('\t') + 1)));
  return `ios-simulator-app-${createHash('sha256').update([`xcode ${xcode}`, ...files].join('\n')).digest('hex')}`;
}

export const listFiles = () => execFileSync('git', ['ls-files', '-s'], { encoding: 'utf8' });
