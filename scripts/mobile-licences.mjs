#!/usr/bin/env node
/**
 * Writes the open-source licenses the React Native app shows (`mobile/src/features/settings/licences.json`):
 * those of its dependencies and of every package Metro puts in the bundle. Run it from `mobile/` after
 * changing a dependency; a test fails until it has been.
 *
 *   npx expo export --platform ios --source-maps --output-dir /tmp/compound-export
 *   node ../scripts/mobile-licences.mjs /tmp/compound-export
 */
import { existsSync, readFileSync, readdirSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const mobile = fileURLToPath(new URL('../mobile/', import.meta.url));
const exported = process.argv[2];
if (!exported) throw new Error('Give the folder that `expo export --source-maps` wrote to');

const scripts = join(resolve(exported), '_expo/static/js/ios');
const map = JSON.parse(readFileSync(join(scripts, readdirSync(scripts).find((file) => file.endsWith('.map'))), 'utf8'));
const { dependencies } = JSON.parse(readFileSync(join(mobile, 'package.json'), 'utf8'));

/** The folder of each package, as one can hold another version of its own. */
const folders = new Set(Object.keys(dependencies).map((name) => `node_modules/${name}`));
for (const source of map.sources) {
  const [folder] = /^.*node_modules\/(?:@[^/]+\/)?[^/]+/.exec(source.slice(source.indexOf('node_modules/'))) ?? [];
  if (source.includes('node_modules/') && folder) folders.add(folder);
}

const texts = [];
const packages = new Map();
for (const folder of folders) {
  const path = join(mobile, folder);
  if (!existsSync(join(path, 'package.json'))) continue;
  const { name, version, license, homepage, repository, author } = JSON.parse(readFileSync(join(path, 'package.json'), 'utf8'));
  const file = readdirSync(path).find((entry) => /^licen[cs]e(\.(md|txt))?$/i.test(entry));
  // Some packages only name their license, and who holds it.
  const holder = typeof author === 'string' ? author : author?.name;
  const link = homepage ?? (typeof repository === 'string' ? repository : repository?.url);
  const text = file ? readFileSync(join(path, file), 'utf8').trim() : [license, holder, link].filter(Boolean).join('\n');
  if (!texts.includes(text)) texts.push(text);
  packages.set(`${name}@${version}`, { name, version, license, text: texts.indexOf(text) });
}

const sorted = [...packages.values()].sort((a, b) => (a.name < b.name ? -1 : a.name > b.name ? 1 : 0));
writeFileSync(join(mobile, 'src/features/settings/licences.json'), `${JSON.stringify({ packages: sorted, texts }, null, 2)}\n`);
console.log(`${sorted.length} packages, ${texts.length} license texts`);
