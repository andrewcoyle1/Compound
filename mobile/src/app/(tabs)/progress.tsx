import { ProgressScreen } from '@/features/progress/ProgressScreen';
import { Tab } from '@/screens';

export { ScreenError as ErrorBoundary } from '@/ScreenError';

export default function Progress() {
  return (
    <Tab name="progress" isDashboard>
      <ProgressScreen />
    </Tab>
  );
}
