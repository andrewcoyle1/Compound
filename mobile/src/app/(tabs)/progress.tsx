import { t } from '@/l10n';
import { NotBuiltScreen } from '@/design/NotBuiltScreen';

export default function Progress() {
  return <NotBuiltScreen title={t('tabProgress')} systemImage="chart.line.uptrend.xyaxis" />;
}
