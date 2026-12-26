import { TodayScreen } from '@/features/today/TodayScreen';
import { launchScenario, scenarioRoute, scenarioSheet } from '@/sample/scenario';
import { Tab } from '@/screens';

export default function Today() {
  return (
    <Tab opens={scenarioRoute(launchScenario())} opensSheet={scenarioSheet(launchScenario())}>
      <TodayScreen />
    </Tab>
  );
}
