/**
 * How every search field matches (`fuzzy_match.dart`): forgiving of typos, case, accents and
 * punctuation. A result's place is decided by whether it matched as typed, then by the field, then by
 * where in the field, then by how many typos it took, then by the order the items came in.
 */

/** A shorter query matches only as typed: one typo in four letters already finds "seat" for "sqat". */
const fuzzyMinLength = 5;
/** The share of a query's letters that may be wrong: one in five to seven, two in eight to eleven. */
const typoShare = 0.26;

export const normalized = (text: string) =>
  text
    .normalize('NFD')
    .replace(/\p{M}+/gu, '')
    .toLowerCase()
    .replace(/[^\p{L}\p{N}]+/gu, ' ')
    .trim();

/** 0 the whole text, 1 its start, 2 a word's start, 3 anywhere. */
function literal(text: string, query: string): number | undefined {
  if (text === query) return 0;
  if (text.startsWith(query)) return 1;
  if (text.includes(` ${query}`)) return 2;
  return text.includes(query) ? 3 : undefined;
}

/** The fewest letters to add, drop or change for `query` to appear somewhere in `text` (Sellers' algorithm). */
function typos(text: string, query: string): number {
  let row = Array.from({ length: query.length + 1 }, (_, index) => index);
  let fewest = row[query.length]!;
  for (const letter of text) {
    const next = [0];
    for (let index = 1; index <= query.length; index++) {
      next.push(Math.min(row[index - 1]! + (query[index - 1] === letter ? 0 : 1), row[index]! + 1, next[index - 1]! + 1));
    }
    row = next;
    fewest = Math.min(fewest, row[query.length]!);
  }
  return fewest;
}

type Rank = [isFuzzy: number, field: number, how: number];
const compare = (a: Rank, b: Rank) => a[0] - b[0] || a[1] - b[1] || a[2] - b[2];

/** The items that match, best first. `fields` gives each one's texts, most important first. A blank query matches nothing. */
export function search<T>(items: readonly T[], query: string, fields: (item: T) => readonly (readonly (string | undefined)[])[]): T[] {
  const needle = normalized(query);
  if (!needle) return [];
  const allowed = needle.length < fuzzyMinLength ? 0 : Math.floor(needle.length * typoShare);
  return items
    .flatMap((item) => {
      const ranks = fields(item).flatMap((texts, field) =>
        texts.flatMap((text): Rank[] => {
          if (!text) return [];
          const value = normalized(text);
          const how = literal(value, needle);
          if (how !== undefined) return [[0, field, how]];
          if (allowed === 0) return [];
          const count = typos(value, needle);
          return count <= allowed ? [[1, field, count]] : [];
        }),
      );
      const best = ranks.sort(compare)[0];
      return best ? { item, best } : [];
    })
    .sort((a, b) => compare(a.best, b.best))
    .map(({ item }) => item);
}
