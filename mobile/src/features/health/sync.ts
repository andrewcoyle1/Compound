import { applyChanges } from '@/data/changes';
import type { Health, HealthScope } from '@/data/health';
import { paths } from '@/data/sources';
import { type DocumentStore, type ReportError, decodeEach } from '@/data/store';
import { addDays, dayKeyOf, startOfDay } from '@/day';
import type { Model } from '@/models/codec';
import { mealLog } from '@/models/nutrition';
import { bodyMeasurement, steps } from '@/models/user';

import { bodyChanges, foodChanges, stepChanges } from './imports';

export type Imported = Extract<HealthScope, 'steps' | 'body' | 'nutrition'>;
export const importedScopes: readonly Imported[] = ['steps', 'body', 'nutrition'];

type Given = { health: Health; store: DocumentStore; uid: string; /** When the account was made: steps and food before it are left out. */ since: Date | undefined; now: () => Date; report: ReportError };
export type HealthSync = ReturnType<typeof healthSync>;

/** Brings what Apple Health holds into the user's documents. It is never essential, so a failure is only reported. */
export function healthSync({ health, store, uid, since, now, report }: Given) {
  const running = new Map<Imported, Promise<void>>();
  const waiting = new Set<Imported>();

  const read = async <M extends Model<any, any>>(collection: string, model: M) => {
    const documents = await store.readAll({ collection, where: [['author_id', '==', uid]] });
    return decodeEach(documents, model, (value) => value, report);
  };

  const imports: Record<Imported, () => Promise<void>> = {
    async steps() {
      const { from, to } = recent();
      const totals = await health.dailySteps(from, to);
      if (totals.size > 0) await applyChanges(store, stepChanges(totals, await read(paths.steps(uid), steps), { uid, now: now(), from }));
    },
    async body() {
      const [from, to] = [new Date(0), recent().to];
      const weights = await health.weights(from, to);
      if (weights.length === 0) return;
      const bodyFat = await health.bodyFat(from, to);
      await applyChanges(store, bodyChanges({ weights, bodyFat }, await read(paths.measurements(uid), bodyMeasurement), uid));
    },
    async nutrition() {
      const { from, to } = recent();
      const totals = await health.dailyFood(from, to);
      if (totals.size > 0) await applyChanges(store, foodChanges(totals, await read(paths.meals(uid), mealLog), { uid, from }));
    },
  };

  /** From the day the account was made, or a year back, to the end of today. */
  function recent() {
    const today = dayKeyOf(now());
    return { from: startOfDay(since ? dayKeyOf(since) : addDays(today, -365)), to: startOfDay(addDays(today, 1)) };
  }

  /** One run of each at a time: a second would read the documents before the first had written. One asked for meanwhile follows it. */
  function run(scope: Imported): Promise<void> {
    const current = running.get(scope);
    if (current) {
      waiting.add(scope);
      return current;
    }
    const work = (async () => {
      do {
        waiting.delete(scope);
        try {
          await imports[scope]();
        } catch (error) {
          report(`Could not read ${scope} from Apple Health`, error);
        }
      } while (waiting.has(scope));
      running.delete(scope);
    })();
    running.set(scope, work);
    return work;
  }

  return {
    /** Asks for access where that is new, then imports. */
    async connect(scope: Imported) {
      if (!health.isAvailable()) return;
      try {
        await health.ask(scope);
      } catch (error) {
        report('Could not ask for access to Apple Health', error);
      }
      await run(scope);
    },
    /** Imports what has been asked about before. It never asks. */
    async refresh(scope: Imported) {
      if (health.isAvailable() && (await health.wasAsked(scope).catch(() => false))) await run(scope);
    },
  };
}
