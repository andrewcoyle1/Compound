import { catalogs } from '@/l10n';

import { type Citation, citationLinkText, citationUrl, citations } from './citations';
import { type Method, methods } from './methods';

const all: [string, Method][] = Object.entries(methods);
const sources: [string, Citation][] = Object.entries(citations);

it("has every one of the Flutter app's methods", () => {
  expect(all).toHaveLength(31);
});

it.each(all)('%s has its text in both languages, and its sources', (_, { title, summary, formula, limitations, ownChoices, citations: cited }) => {
  for (const messages of Object.values(catalogs)) {
    for (const key of [title, summary, limitations, ownChoices]) {
      if (key) expect(messages[key]).toBeTruthy();
    }
  }
  expect(formula).toBeTruthy();
  expect(cited.length).toBeGreaterThan(0);
  expect(new Set(cited).size).toBe(cited.length);
});

it.each(sources)('%s is a finished reference, named after its year', (name, citation) => {
  expect(citation.reference).not.toMatch(/to confirm|[[\]]|,\.$/);
  const year = /\d{4}/.exec(name)?.[0];
  if (year) expect(citation.reference).toContain(year);
  // A source that can't be opened has to say so.
  if (!citationUrl(citation)) expect(citation.reference).toMatch(/No DOI|[Uu]nreviewed/);
});

it('cites every source somewhere', () => {
  const cited = new Set(all.flatMap(([, method]) => method.citations));
  expect(sources.filter(([, citation]) => !cited.has(citation)).map(([name]) => name)).toEqual([]);
});

it('links to the DOI, or to the address of a source without one', () => {
  expect(citationLinkText(citations.epley1985)).toBeUndefined();
  expect(citationLinkText(citations.mifflin1990)).toBe('doi:10.1093/ajcn/51.2.241');
  expect(citationUrl(citations.mifflin1990)).toBe('https://doi.org/10.1093/ajcn/51.2.241');
  expect(citationUrl(citations.nice2025)).toBe('https://www.nice.org.uk/guidance/NG246');
});
