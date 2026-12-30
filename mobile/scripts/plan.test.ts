import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';

import { isNative, nativeKey } from './native-key';
import { changedStrings, choose, fileOf, mainScreens, mostScreens, scenariosIn, screens } from './screens';

const root = join(__dirname, '..');

describe('the native half', () => {
  const listing = (files: Record<string, string>) => Object.entries(files).map(([path, hash]) => `100644 ${hash} 0\t${path}`).join('\n');
  const files = { 'package-lock.json': 'a', 'targets/widgets/HomeWidgets.swift': 'b', 'src/format.ts': 'c' };
  const key = nativeKey(listing(files), '27.2');

  it.each([
    'app.config.ts', 'package.json', 'package-lock.json', 'patches/@expo+ui+58.2.1.patch', 'plugins/withAppSources.js', 'locales/es.json',
    'modules/views/ios/CompoundViews.podspec', 'modules/views/ios/images/share-card-mark.png', 'targets/app/AppIntents.swift',
    'targets/widgets/Assets.xcassets/Exercises/Contents.json', 'assets/AppIcon.icon/icon.json', 'scripts/simulator-app.sh',
    'src/features/today/Ring.swift', 'something/new.txt',
  ])('is built again for %s', (path) => expect(isNative(path)).toBe(true));

  it.each(['src/features/today/TodayScreen.ios.tsx', 'src/l10n/own.en.json', 'assets/exercises/HackSquat.webp', 'app.config.test.ts', 'README.md', 'scripts/screens.ts'])(
    'is kept for %s', (path) => expect(isNative(path)).toBe(false));

  it('has another key when a native file is changed, added or taken away, or Xcode is another', () => {
    expect(nativeKey(listing({ ...files, 'targets/widgets/HomeWidgets.swift': 'x' }), '27.2')).not.toBe(key);
    expect(nativeKey(listing({ ...files, 'modules/new/ios/New.swift': 'x' }), '27.2')).not.toBe(key);
    expect(nativeKey(listing({ 'package-lock.json': 'a' }), '27.2')).not.toBe(key);
    expect(nativeKey(listing(files), '27.3')).not.toBe(key);
  });

  it('has the same key when only JavaScript changed', () => {
    expect(nativeKey(listing({ ...files, 'src/format.ts': 'x', 'src/new.tsx': 'y' }), '27.2')).toBe(key);
  });
});

describe('the list of screens', () => {
  it('has every scenario once', () => {
    const scenarios = scenariosIn(readFileSync(join(root, 'src/sample/scenario.ts'), 'utf8'));
    expect(scenarios.length).toBeGreaterThan(100);
    expect(Object.values(screens).flat().sort()).toEqual([...scenarios].sort());
  });

  it('names files there are', () => {
    expect(Object.keys(screens).filter((screen) => !fileOf(root, screen))).toEqual([]);
  });
});

describe('the screens photographed', () => {
  it('are those of a screen that changed', () => {
    expect(choose(root, ['src/features/gyms/StacksScreen.ios.tsx']).photographed).toContain('stacks');
    expect(choose(root, ['src/features/social/ReportSheet.ios.tsx']).photographed).toContain('report');
    expect(choose(root, ['src/features/social/ReportSheet.ios.tsx']).photographed).not.toContain('gym');
  });

  it('start with the screen a change is about, when it also changes what all share', () => {
    expect(choose(root, ['src/design/tokens.ios.ts', 'src/features/gyms/StacksScreen.ios.tsx']).photographed.slice(0, 3)).toContain('stacks');
  });

  it('are as many as allowed, and the rest are named', () => {
    const { photographed, left } = choose(root, ['src/design/tokens.ios.ts']);
    expect(photographed).toHaveLength(mostScreens);
    expect(left.length).toBeGreaterThan(50);
  });

  it('are the main ones for the frame around every screen', () => {
    expect(choose(root, ['src/screens.tsx']).photographed).toEqual(mainScreens);
    expect(choose(root, ['src/sample/coach.ts']).photographed).toEqual(mainScreens);
  });

  it('are the main ones for the native half, which could stop the app from starting', () => {
    expect(choose(root, ['package-lock.json']).photographed).toEqual(mainScreens);
    expect(choose(root, ['modules/views/ios/Removed.swift']).photographed).toEqual(mainScreens);
  });

  it('are none for tests and documents', () => {
    expect(choose(root, ['src/format.test.ts', 'README.md', '../contracts/README.md']).photographed).toEqual([]);
  });

  it('always include new ones', () => {
    const added = Array.from({ length: mostScreens + 2 }, (_, index) => `new${index}`);
    expect(choose(root, ['src/screens.tsx'], { added }).photographed).toEqual(added);
  });
});

describe('a small app', () => {
  let small: string;
  const write = (path: string, text: string) => {
    mkdirSync(dirname(join(small, path)), { recursive: true });
    writeFileSync(join(small, path), text);
  };
  beforeAll(() => {
    small = mkdtempSync(join(tmpdir(), 'screens-'));
    write('src/features/gyms/GymScreen.ios.tsx', "import {\n  Row,\n} from './row';\nimport type { Food } from '@/food';\nt('gymTitle');");
    write('src/features/gyms/row.ts', "export { icon } from '@/design/icon';");
    write('src/design/icon.ts', "export const icon = require('@assets/exercises/a.webp');");
    write('src/food.ts', '');
    write('assets/exercises/a.webp', '');
    write('src/features/social/PersonScreen.ios.tsx', "import '@/food';");
  });
  afterAll(() => rmSync(small, { recursive: true }));

  it('is followed through imports, exports and pictures, but not types', () => {
    expect(choose(small, ['assets/exercises/a.webp']).photographed).toEqual(['gym']);
    expect(choose(small, ['src/food.ts']).photographed).toEqual(['person']);
  });

  it('counts changed words as the screens that say them', () => {
    expect(choose(small, ['src/l10n/own.en.json'], { strings: ['gymTitle'] }).photographed).toEqual(['gym']);
    expect(changedStrings('{"a":"1","b":"2"}', '{"a":"1","b":"3","c":"4"}')).toEqual(['b', 'c']);
  });
});
