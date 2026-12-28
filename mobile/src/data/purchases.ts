/** The subscription, as the store tells it (`purchases_repository`). The store account goes by the Firebase uid, as in the older apps and the coach's own check. */
import type { Stop } from './store';

export type Period = 'year' | 'month' | 'week' | 'day';
export type Plan = { id: string; title: string; about: string; price: string; period?: Period };

/** Whether any subscription is active. Not known until the store has answered for whoever is signed in. */
export type Subscription = { isActive: boolean; isKnown: boolean };

/** Yearly first. Development builds sell products of their own. */
export const planIds = (isProduction: boolean) => ['yearly', 'monthly'].map((plan) => `com.andrewcoyle.compound.${isProduction ? '' : 'dev.'}${plan}`);

/** Until the store answers, the user counts as a subscriber: sending someone who pays to the paywall over a slow network is the worse mistake. */
export const isPremium = ({ isActive, isKnown }: Subscription) => isActive || !isKnown;

/** The unit of an ISO 8601 period such as `P1M`. None for something bought once. */
export function periodOf(iso: string | null | undefined): Period | undefined {
  const units: Record<string, Period> = { Y: 'year', M: 'month', W: 'week', D: 'day' };
  return units[iso?.at(-1) ?? ''];
}

/** How buying ended without a subscription. `pending` waits for someone's approval, and `owned` is one the store account has already. */
export type PurchaseFailure = 'cancelled' | 'pending' | 'owned' | 'failed';
export class PurchaseRefused extends Error {
  constructor(
    readonly failure: PurchaseFailure,
    cause?: unknown,
  ) {
    super(`The purchase was not made: ${failure}`, { cause });
  }
}

export interface Purchases {
  /** Whether a real store is behind it. */
  readonly hasStore: boolean;
  subscription(): Subscription;
  /** Tells of every change, until stopped. */
  watch(onChange: (subscription: Subscription) => void): Stop;
  logIn(uid: string, email?: string): Promise<void>;
  /** What was known of this user is forgotten at once, so the next never inherits it. */
  logOut(): Promise<void>;
  /** The plans on sale, in the order given. */
  plans(ids: readonly string[]): Promise<Plan[]>;
  /** Whether a subscription is active afterwards. Throws `PurchaseRefused`. */
  buy(plan: Plan): Promise<boolean>;
  restore(): Promise<boolean>;
  /** Tells RevenueCat of what was bought on the App Store's own screen. Whether a subscription is active afterwards. */
  sync(): Promise<boolean>;
}

/** Holds what the store last said, for a `Purchases` to tell its listeners. */
export function subscriptionHolder(first: Subscription) {
  let current = first;
  const listeners = new Set<(subscription: Subscription) => void>();
  return {
    subscription: () => current,
    set(next: Subscription) {
      if (next.isActive === current.isActive && next.isKnown === current.isKnown) return;
      current = next;
      for (const listener of listeners) listener(next);
    },
    watch(onChange: (subscription: Subscription) => void): Stop {
      listeners.add(onChange);
      return () => void listeners.delete(onChange);
    },
  };
}

const samplePlans: Plan[] = [
  { id: 'com.andrewcoyle.compound.dev.yearly', title: 'Pro Annual', about: 'Unlock workout, AI nutrition, and weight tracking.', price: '£29.99', period: 'year' },
  { id: 'com.andrewcoyle.compound.dev.monthly', title: 'Pro Monthly', about: 'Unlock workout, AI nutrition, and weight tracking.', price: '£4.99', period: 'month' },
];

/** A store with nothing behind it, for samples, tests, and a build without a RevenueCat key. */
export function memoryPurchases({ isActive = true, hasStore = false } = {}): Purchases {
  const holder = subscriptionHolder({ isActive, isKnown: false });
  let owns = isActive;
  return {
    hasStore,
    subscription: holder.subscription,
    watch: holder.watch,
    logIn: async () => holder.set({ isActive: owns, isKnown: true }),
    logOut: async () => holder.set({ isActive: false, isKnown: false }),
    plans: async (ids) => ids.flatMap((id) => samplePlans.find((plan) => plan.id === id) ?? []),
    async buy() {
      owns = true;
      holder.set({ isActive: true, isKnown: true });
      return true;
    },
    restore: async () => owns,
    sync: async () => owns,
  };
}
