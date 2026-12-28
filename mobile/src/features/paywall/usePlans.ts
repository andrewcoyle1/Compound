import Constants from 'expo-constants';
import * as Haptics from 'expo-haptics';
import { useCallback, useEffect, useState } from 'react';
import { Alert } from 'react-native';

import { track } from '@/data/analytics';
import { type Plan, PurchaseRefused, planIds } from '@/data/purchases';
import { reportError } from '@/data/store';
import { useSession } from '@/features/auth/SessionProvider';
import { t } from '@/l10n';

const ids = planIds(Constants.expoConfig?.ios?.bundleIdentifier === 'com.andrewcoyle.compound');

const tell = (title: string, message: string, isError = true) => {
  if (isError) void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Error);
  Alert.alert(title, message);
};

const endings = { cancelled: 'PaywallView_Purchase_Cancelled', pending: 'PaywallView_Purchase_Pending', owned: 'PaywallView_Purchase_AlreadyOwned' } as const;

/** The plans on sale, buying the chosen one, and restoring (`paywall_cubit.dart`). `onSubscribed` once a subscription is active. */
export function usePlans(onSubscribed: () => void) {
  const { purchases } = useSession();
  /** Undefined while the store is asked. */
  const [plans, setPlans] = useState<Plan[] | 'failed'>();
  const [selectedId, setSelectedId] = useState<string>();
  const [isPending, setIsPending] = useState(false);
  const [isBusy, setIsBusy] = useState(false);

  const load = useCallback(() => {
    setPlans(undefined);
    purchases.plans(ids).then(setPlans, (error: unknown) => {
      reportError('Could not load the plans', error);
      setPlans('failed');
    });
  }, [purchases]);
  useEffect(load, [load]);

  const onSale = Array.isArray(plans) ? plans : [];
  const selected = onSale.find(({ id }) => id === selectedId) ?? onSale[0];

  const about = (plan: Plan) => ({ product_id: plan.id, product_title: plan.title, product_price_string: plan.price, product_product_duration: plan.period });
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
      tell(t('paywallNothingToRestore'), t('paywallNothingToRestoreApple'), false);
    } catch (error) {
      reportError('Could not restore the subscription', error);
      tell(t('paywallRestoreFailed'), t('paywallLoadFailedMessage'));
    }
  };
  const subscribe = async () => {
    if (!selected) return;
    track('PaywallView_Purchase_Start', about(selected));
    try {
      if (!(await purchases.buy(selected))) return;
      track('PaywallView_Purchase_Success', about(selected));
      done();
    } catch (error) {
      const failure = error instanceof PurchaseRefused ? error.failure : 'failed';
      if (failure !== 'failed') track(endings[failure], about(selected));
      if (failure === 'cancelled') return;
      if (failure === 'pending') return setIsPending(true);
      if (failure === 'owned') return restore();
      reportError('Could not buy the subscription', error);
      tell(t('paywallPurchaseFailed'), t('paywallLoadFailedMessage'));
    }
  };
  /** One at a time: a second tap would ask the store twice. */
  const once = (work: () => Promise<void>) => () => {
    if (isBusy) return;
    setIsBusy(true);
    void work().finally(() => setIsBusy(false));
  };

  return { plans, selected, select: (plan: Plan) => setSelectedId(plan.id), isPending, isBusy, load, subscribe: once(subscribe), restore: once(restore) };
}

const periods = { year: 'paywallPeriodYear', month: 'paywallPeriodMonth', week: 'paywallPeriodWeek', day: 'paywallPeriodDay' } as const;

/** "£4.99 / 1 month": what is charged, and how often. */
export const priceOf = ({ price, period }: Plan) => (period ? t('paywallPricePeriod', { price, period: t(periods[period]) }) : price);
