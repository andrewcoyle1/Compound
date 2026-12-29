import { NutritionScreen } from '@/features/nutrition/NutritionScreen';
import { Tab } from '@/screens';

export default function Nutrition() {
  return (
    <Tab name="nutrition" isDashboard>
      <NutritionScreen />
    </Tab>
  );
}
