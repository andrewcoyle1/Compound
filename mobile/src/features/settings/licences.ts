import file from './licences.json';

/** The open-source packages in the app, each once, by name (`scripts/mobile-licences.mjs`). */
export const packages = file.packages.map(({ text, ...rest }) => ({ ...rest, id: `${rest.name}@${rest.version}`, text: file.texts[text] ?? '' }));
