import { NutritionScreen } from '@/features/nutrition/NutritionScreen';
import { Tab } from '@/screens';

export { ScreenError as ErrorBoundary } from '@/ScreenError';

export default function Nutrition() {
  return (
    <Tab name="nutrition" isDashboard>
      <NutritionScreen />
    </Tab>
  );
}
