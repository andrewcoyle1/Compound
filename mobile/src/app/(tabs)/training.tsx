import { TrainingScreen } from '@/features/programs/TrainingScreen';
import { Tab } from '@/screens';

export { ScreenError as ErrorBoundary } from '@/ScreenError';

export default function Training() {
  return (
    <Tab name="training">
      <TrainingScreen />
    </Tab>
  );
}
