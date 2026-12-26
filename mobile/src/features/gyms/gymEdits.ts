import { paths } from '@/data/sources';
import type { DocumentStore, Stop } from '@/data/store';
import { type GymProfile, gymProfile } from '@/models/gym';

import { gymToSave } from './gym';

type Draft = { gym: GymProfile; isDirty: boolean };
type Options = {
  store: DocumentStore;
  untitled: () => string;
  now?: () => Date;
  /** How long after the last change a gym is saved. */
  delay?: number;
  onError: (error: unknown) => void;
};

/**
 * The gyms being edited, shared by the screens that edit them. A change shows at once and is saved a
 * moment after the last one, so none is lost if the app is closed. A new gym is only here until its
 * first change.
 */
export function gymEdits({ store, untitled, now = () => new Date(), delay = 1000, onError }: Options) {
  const drafts = new Map<string, Draft>();
  const timers = new Map<string, ReturnType<typeof setTimeout>>();
  const listeners = new Set<() => void>();
  const set = (id: string, draft: Draft | undefined) => {
    if (draft) drafts.set(id, draft);
    else drafts.delete(id);
    listeners.forEach((listener) => listener());
  };
  const stopTimer = (id: string) => {
    clearTimeout(timers.get(id));
    timers.delete(id);
  };

  const save = async (id: string): Promise<void> => {
    stopTimer(id);
    const draft = drafts.get(id);
    if (!draft?.isDirty) return;
    const saved = gymToSave(draft.gym, { now: now(), untitled: untitled() });
    set(id, { gym: saved, isDirty: false });
    try {
      await store.merge(`${paths.gyms(saved.authorId)}/${id}`, gymProfile.encode(saved));
    } catch (error) {
      const current = drafts.get(id);
      if (current) set(id, { ...current, isDirty: true });
      onError(error);
    }
  };

  return {
    subscribe(listener: () => void): Stop {
      listeners.add(listener);
      return () => listeners.delete(listener);
    },
    read: (id: string) => drafts.get(id)?.gym,
    begin: (gym: GymProfile) => set(gym.id, { gym, isDirty: false }),
    /** Changes a gym, from the one `stored` when it isn't being edited yet. */
    edit(id: string, stored: GymProfile | undefined, change: (gym: GymProfile) => GymProfile) {
      const gym = drafts.get(id)?.gym ?? stored;
      if (!gym) return;
      set(id, { gym: change(gym), isDirty: true });
      stopTimer(id);
      timers.set(id, setTimeout(() => void save(id), delay));
    },
    /** Once what is stored is what was saved, it is followed again, so another device's changes show. */
    settle(stored: GymProfile) {
      const draft = drafts.get(stored.id);
      if (draft && !draft.isDirty && stored.dateModified.getTime() === draft.gym.dateModified.getTime()) set(stored.id, undefined);
    },
    /** Forgets a gym that is being deleted, so nothing writes it back. */
    drop(id: string) {
      stopTimer(id);
      set(id, undefined);
    },
    /** Saves everything still waiting. */
    flush: () => Promise.all([...timers.keys()].map(save)),
  };
}

export type GymEdits = ReturnType<typeof gymEdits>;
