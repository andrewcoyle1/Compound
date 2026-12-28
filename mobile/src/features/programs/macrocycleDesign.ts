/** Putting mesocycles in a row to be done one after another (`macrocycle_draft_cubit.dart`, `macrocycle_rules.dart`). */
import type { Macrocycle, Mesocycle } from '@/models/training';

import type { Program } from './writes';

/** One mesocycle in the row, which can hold the same one twice. `from` is the place it had when it was opened. */
export type Entry = { key: string; mesocycleId: string; from?: number };
export type MacrocycleDraft = {
  name: string;
  entries: Entry[];
  /** Where to join it: an entry, else the first, and a microcycle counted from 0. */
  startKey?: string;
  startMicrocycle: number;
};

/** What there is to change. Mesocycles deleted since are left out. */
export const draftOf = (macrocycle: Macrocycle | undefined, mesocycles: readonly Mesocycle[]): MacrocycleDraft => ({
  name: macrocycle?.name ?? '',
  entries: (macrocycle?.mesocycleIds ?? []).flatMap((mesocycleId, from) => (mesocycles.some(({ id }) => id === mesocycleId) ? [{ key: `opened-${from}`, mesocycleId, from }] : [])),
  startMicrocycle: 0,
});

/** Whether closing would lose anything. Where it starts is only used by starting it. */
export const isChanged = (draft: MacrocycleDraft, opened: MacrocycleDraft) =>
  draft.name !== opened.name || draft.entries.map(({ key }) => key).join() !== opened.entries.map(({ key }) => key).join();

export const canSave = ({ name, entries }: MacrocycleDraft) => name.trim() !== '' && entries.length > 0;

/** An unnamed one takes its first mesocycle's name. */
export const adding = (draft: MacrocycleDraft, { id, name }: Mesocycle, key: string): MacrocycleDraft => ({
  ...draft,
  name: draft.name.trim() ? draft.name : name,
  entries: [...draft.entries, { key, mesocycleId: id }],
});

/** Where it would be joined, and how many microcycles there are to choose from. */
export function startOf({ entries, startKey, startMicrocycle }: MacrocycleDraft, mesocycles: readonly Mesocycle[]) {
  const index = Math.max(0, entries.findIndex(({ key }) => key === startKey));
  const microcycles = Math.max(1, mesocycles.find(({ id }) => id === entries[index]?.mesocycleId)?.numMicrocycles ?? 1);
  return { index, microcycles, microcycle: Math.min(startMicrocycle, microcycles - 1) };
}

/**
 * The macrocycle as laid out. One under way stays on the mesocycle being done wherever that was moved, with what was
 * skipped in it. When that one was taken out, the one now in its place starts afresh.
 */
export function laidOut(draft: MacrocycleDraft, opened: Macrocycle | undefined, { profile, now, newId }: Pick<Program, 'profile' | 'now' | 'newId'>): Macrocycle {
  const name = draft.name.trim();
  const mesocycleIds = draft.entries.map(({ mesocycleId }) => mesocycleId);
  if (!opened) {
    return {
      id: newId(), authorId: profile.userId, name, mesocycleIds, status: 'notStarted', mesocycleIndex: 0, mesocycleStartedAt: now, skips: [], iteration: 1,
      dateCreated: now, dateModified: now,
    };
  }
  const placeNow = (place: number) => draft.entries.findIndex(({ from }) => from === place);
  const skips = opened.skips.flatMap((skip) => {
    const mesocycleIndex = placeNow(skip.mesocycleIndex);
    return mesocycleIndex < 0 ? [] : [{ ...skip, mesocycleIndex }];
  });
  const edited = { ...opened, name, mesocycleIds, skips, dateModified: now };
  const place = placeNow(opened.mesocycleIndex);
  if (place >= 0) return { ...edited, mesocycleIndex: place };
  const mesocycleIndex = Math.min(opened.mesocycleIndex, Math.max(0, mesocycleIds.length - 1));
  return opened.status === 'active'
    ? { ...edited, skips: skips.filter((skip) => skip.mesocycleIndex !== mesocycleIndex), mesocycleIndex, startMicrocycleIndex: undefined, mesocycleStartedAt: now }
    : { ...edited, mesocycleIndex };
}
