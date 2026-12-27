import { ProgressScreen } from '@/features/progress/ProgressScreen';
import { Tab } from '@/screens';

export default function Progress() {
  return (
    <Tab name="progress" isDashboard>
      <ProgressScreen />
    </Tab>
  );
}
