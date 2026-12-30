/**
 * Which exercise a sheet's name is (`exercise_name_matcher.dart`), by the strictest rule that fits. Never a guess: a rule
 * that fits several exercises fits none, and a word that makes it another lift is never passed over. `suggestions` are for
 * the user to choose from.
 */
import type { Exercise } from '@/models/training';

export type NameMatcher = {
  match: (name: string) => Exercise | undefined;
  /** The nearest by the words they share, best first. */
  suggestions: (name: string) => Exercise[];
};

type Words = ReadonlySet<string>;
/** Each of an exercise's names, and what is compared of it. */
type Entry = { exercise: Exercise; names: { plain: string; expanded: string; words: Words }[] };

const mostSuggestions = 3;

export function nameMatcher(library: readonly Exercise[]): NameMatcher {
  const entries: Entry[] = library.map((exercise) => ({
    exercise,
    names: [exercise.name, ...exercise.alternateNames].map((name) => ({ plain: plain(name), expanded: expanded(name), words: wordsOf(name) })),
  }));
  const only = (test: (name: Entry['names'][number]) => boolean) => one(entries.filter(({ names }) => names.some(test)).map(({ exercise }) => exercise));

  /** The one with the longest name that the sheet's only adds words to. */
  const longestWithin = (words: Words) => {
    const found = entries.flatMap(({ exercise, names }) =>
      names.flatMap(({ words: own }) => (own.size >= 2 && holds(words, own) && !changesTheLift(without(words, own), exercise) ? [{ size: own.size, exercise }] : [])),
    );
    const longest = Math.max(...found.map(({ size }) => size));
    return one(found.filter(({ size }) => size === longest).map(({ exercise }) => exercise));
  };

  return {
    match(name) {
      const trimmed = name.trim();
      const exact = library.find((exercise) => exercise.name === trimmed) ?? library.find(({ alternateNames }) => alternateNames.includes(trimmed));
      if (exact) return exact;
      const [asPlain, asExpanded, words] = [plain(trimmed), expanded(trimmed), wordsOf(trimmed)];
      if (!asPlain) return undefined;
      const same = only((own) => own.plain === asPlain) ?? only((own) => own.expanded === asExpanded);
      if (same || words.size < 2) return same;
      return (
        only((own) => own.words.size === words.size && holds(words, own.words)) ??
        only((own) => own.words.size > words.size && holds(own.words, words) && [...without(own.words, words)].every((word) => qualifiers.has(word))) ??
        longestWithin(words)
      );
    },
    suggestions(name) {
      const words = wordsOf(name);
      const scoreOf = (own: Words) => {
        const shared = [...own].filter((word) => words.has(word)).length;
        return shared === 0 ? 0 : shared / (own.size + words.size - shared);
      };
      return entries
        .map(({ exercise, names }) => ({ exercise, score: Math.max(...names.map(({ words: own }) => scoreOf(own))) }))
        .filter(({ score }) => score > 0)
        .sort((a, b) => b.score - a.score || (a.exercise.name < b.exercise.name ? -1 : 1))
        .slice(0, mostSuggestions)
        .map(({ exercise }) => exercise);
    },
  };
}

const one = (found: readonly Exercise[]) => (new Set(found.map(({ id }) => id)).size === 1 ? found[0] : undefined);
const holds = (words: Words, others: Words) => [...others].every((word) => words.has(word));
const without = (words: Words, others: Words): Words => new Set([...words].filter((word) => !others.has(word)));

/** A word that names another lift, or an implement that isn't the exercise's own: "DB RDL" isn't the barbell one. */
function changesTheLift(added: Words, exercise: Exercise): boolean {
  if ([...added].some((word) => defining.has(word))) return true;
  const own = [...wordsOf(exercise.name)].filter((word) => implementsUsed.has(word));
  const others = [...added].filter((word) => implementsUsed.has(word));
  return own.length > 0 && others.length > 0 && !others.some((word) => own.includes(word));
}

/** "Pull-Down (Wide)" is "pull down wide". */
const plain = (name: string) => name.toLowerCase().replaceAll('°', ' degree ').replace(/[^\p{L}\p{N}]+/gu, ' ').trim();

const expanded = (name: string) => abbreviations.reduce((words, [short, long]) => words.replaceAll(` ${short} `, ` ${long} `), ` ${plain(name)} `).trim();

/** Without what is in brackets, and words that say nothing. */
const wordsOf = (name: string): Words => new Set(expanded(name.replace(/\([^)]*\)/g, ' ')).split(' ').filter((word) => word !== '' && !fillers.has(word)));

const fillers = new Set(['the', 'a', 'of', 'with', 'on', 'and', 'w']);
/** Words the library's name may add and still be the same lift. */
const qualifiers = new Set(['seated', 'standing', 'kneeling', 'lying', 'cable', 'machine', 'lever', 'pin', 'loaded', 'plate', 'smith', 'degree', '45']);
/** Grips, attachments and variants that name their own lift. */
const defining = new Set(['bayesian', 'concentration', 'wrist', 'reverse', 'split', 'wide', 'close', 'neutral', 'dual', 'single', 'preacher', 'spider']);
const implementsUsed = new Set(['dumbbell', 'barbell', 'kettlebell', 'cable', 'machine', 'smith', 'ez', 'band', 'lever', 'trap']);
/** In this order: one can make another. */
const abbreviations = [
  ['db', 'dumbbell'], ['bb', 'barbell'], ['sm', 'smith machine'], ['1 arm', 'single arm'], ['one arm', 'single arm'], ['pulldown', 'pull down'], ['flye', 'fly'],
  ['rdl', 'romanian deadlift'], ['ez barbell', 'ez bar'], ['pressdown', 'pushdown'], ['press down', 'pushdown'], ['push down', 'pushdown'],
  ['skullcrusher', 'skull crusher'], ['hyperextension', 'back extension'], ['hamstring curl', 'leg curl'],
] as const;
