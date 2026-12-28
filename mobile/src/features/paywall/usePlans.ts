import * as Haptics from 'expo-haptics';
import { useCallback, useEffect, useState } from 'react';
import { Alert } from 'react-native';

import { type EventParameters, track } from '@/data/analytics';
import { type Plan, type PurchaseFailure, PurchaseRefused, planIds } from '@/data/purchases';
import { reportError } from '@/data/store';
import { useSession } from '@/features/auth/SessionProvider';
import { flavor } from '@/flavor';
import { t } from '@/l10n';
import { tellFailure } from '@/tellFailure';

export const plansOnSale = planIds(flavor.isProduction);

const endings = { cancelled: 'PaywallView_Purchase_Cancelled', pending: 'PaywallView_Purchase_Pending', owned: 'PaywallView_Purchase_AlreadyOwned' } as const;

/** What every paywall does once a purchase ends, and restoring. `onSubscribed` once a subscription is active. */
function usePurchasing(onSubscribed: () => void) {
  const { purchases } = useSession();
  const [isPending, setIsPending] = useState(false);
  const [isBusy, setIsBusy] = useState(false);

  const done = () => {
    void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
    onSubscribed();
  };
  const restore = async () => {
    try {
      if (await purchases.restore()) {
        track('PaywallView_Restore_Success');
        return done();
      }
      track('PaywallView_Restore_Empty');
      // The commonest end of a restore, and no error: another store account, or one that lapsed.
      Alert.alert(t('paywallNothingToRestore'), t('paywallNothingToRestoreApple'));
    } catch (error) {
      reportError('Could not restore the subscription', error);
      tellFailure(t('paywallRestoreFailed'), t('paywallLoadFailedMessage'));
    }
  };
  /** The purchase ended without a subscription. */
  const refused = async (failure: PurchaseFailure, about: EventParameters, error: unknown) => {
    if (failure !== 'failed') track(endings[failure], about);
    if (failure === 'cancelled') return;
    if (failure === 'pending') return setIsPending(true);
    if (failure === 'owned') return restore();
    reportError('Could not buy the subscription', error);
    tellFailure(t('paywallPurchaseFailed'), t('paywallLoadFailedMessage'));
  };
  /** One at a time: a second tap would ask the store twice. */
  const once = (work: () => Promise<void>) => {
    if (isBusy) return;
    setIsBusy(true);
    void work().finally(() => setIsBusy(false));
  };
  return { purchases, isPending, isBusy, done, refused, once, restore: () => once(restore) };
}

/** Compound's own paywall: the plans on sale, and buying the chosen one (`paywall_cubit.dart`). */
export function usePlans(onSubscribed: () => void) {
  const { purchases, isPending, isBusy, done, refused, once, restore } = usePurchasing(onSubscribed);
  /** Undefined while the store is asked. */
  const [plans, setPlans] = useState<Plan[] | 'failed'>();
  const [selectedId, setSelectedId] = useState<string>();

  const load = useCallback(() => {
    setPlans(undefined);
    purchases.plans(plansOnSale).then(setPlans, (error: unknown) => {
      reportError('Could not load the plans', error);
      setPlans('failed');
    });
  }, [purchases]);
  useEffect(load, [load]);

  const onSale = Array.isArray(plans) ? plans : [];
  const selected = onSale.find(({ id }) => id === selectedId) ?? onSale[0];

  const subscribe = async () => {
    if (!selected) return;
    const about = { product_id: selected.id, product_title: selected.title, product_price_string: selected.price, product_product_duration: selected.period };
    track('PaywallView_Purchase_Start', about);
    try {
      if (!(await purchases.buy(selected))) return;
      track('PaywallView_Purchase_Success', about);
      done();
    } catch (error) {
      await refused(error instanceof PurchaseRefused ? error.failure : 'failed', about, error);
    }
  };
  return { plans, selected, select: (plan: Plan) => setSelectedId(plan.id), isPending, isBusy, load, subscribe: () => once(subscribe), restore };
}

/** How a purchase on the App Store's own screen ended. */
export type StoreEnding = { id: string; ending: 'bought' | Exclude<PurchaseFailure, 'owned'>; reason?: string };

/** The App Store's own screen, which sells the plans itself. RevenueCat hears of a purchase afterwards. */
export function useStorePlans(onSubscribed: () => void) {
  const { purchases, isPending, isBusy, done, refused, once, restore } = usePurchasing(onSubscribed);
  const buy = (id: string) => track('PaywallView_Purchase_Start', { product_id: id });
  const end = ({ id, ending, reason }: StoreEnding) => {
    const about = { product_id: id };
    if (ending !== 'bought') return void refused(ending, about, reason);
    track('PaywallView_Purchase_Success', about);
    once(async () => {
      try {
        if (await purchases.sync()) done();
      } catch (error) {
        // Paid for, but not known of yet. Restoring asks again.
        reportError('Could not tell RevenueCat of a purchase', error);
        tellFailure(t('paywallRestoreFailed'), t('paywallLoadFailedMessage'));
      }
    });
  };
  return { isPending, isBusy, onStart: buy, onEnd: end, restore };
}

/** RevenueCat's paywall buys and restores by itself, says so itself when there is nothing to restore, and reports here. */
export function useDesignedPlans(onSubscribed: () => void) {
  const { done } = usePurchasing(onSubscribed);
  const ended = (event: 'Purchase' | 'Restore') => (isActive: boolean) => {
    track(`PaywallView_RevenueCat_${event}_Complete`, { hasActiveEntitlement: isActive });
    if (isActive) done();
  };
  return { onPurchase: ended('Purchase'), onRestore: ended('Restore') };
}

const periods = { year: 'paywallPeriodYear', month: 'paywallPeriodMonth', week: 'paywallPeriodWeek', day: 'paywallPeriodDay' } as const;

/** "£4.99 / 1 month": what is charged, and how often. */
export const priceOf = ({ price, period }: Plan) => (period ? t('paywallPricePeriod', { price, period: t(periods[period]) }) : price);
