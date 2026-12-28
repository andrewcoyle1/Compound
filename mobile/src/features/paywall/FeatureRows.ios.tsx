import { ListRow } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { t } from '@/l10n';

const features = [
  ['subscriptionFeaturePlans', 'subscriptionFeaturePlansDetail', Symbol.mesocycle],
  ['subscriptionFeatureCoaching', 'subscriptionFeatureCoachingDetail', Symbol.knowledgeBase],
  ['subscriptionFeatureProgress', 'subscriptionFeatureProgressDetail', Symbol.analytics],
  ['subscriptionFeatureHealthApple', 'subscriptionFeatureHealthAppleDetail', Symbol.health],
  ['subscriptionFeatureAccountability', 'subscriptionFeatureAccountabilityDetail', Symbol.notifications],
] as const;

/** What the subscription includes, for "Why Subscribe?" and the paywall. */
export const FeatureRows = () => features.map(([title, detail, symbol]) => <ListRow key={title} title={t(title)} subtitle={t(detail)} subtitleLines={4} systemImage={symbol} />);
