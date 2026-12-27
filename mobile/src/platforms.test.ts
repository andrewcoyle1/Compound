import { readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';

/**
 * iOS is SwiftUI and Android is Material, so a view is written for each: `X.ios.tsx` and `X.android.tsx`,
 * over the same hooks and rules. A view missing on Android then fails that build instead of borrowing iOS's.
 */
const files = readdirSync(__dirname, { recursive: true, encoding: 'utf8' }).filter((file) => /\.tsx?$/.test(file) && !file.includes('.test.'));
const importing = (what: RegExp, suffix: string) =>
  files.filter((file) => !file.includes(`.${suffix}.`) && what.test(readFileSync(join(__dirname, file), 'utf8')));

it('keeps SwiftUI, its symbols and its colors in iOS files', () => {
  expect(importing(/@expo\/ui\/swift-ui|expo-symbols|DynamicColorIOS/, 'ios')).toEqual([]);
});

it('keeps Material views in Android files', () => {
  expect(importing(/@expo\/ui\/jetpack-compose/, 'android')).toEqual([]);
});
