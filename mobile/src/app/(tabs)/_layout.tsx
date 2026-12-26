import { router } from 'expo-router';
import { NativeTabs } from 'expo-router/native-tabs';
import { useEffect } from 'react';

import { Colors } from '@/design/tokens';
import { mealDraft } from '@/features/nutrition/mealDraft';
import { WorkoutAccessory } from '@/features/workout/WorkoutAccessory';
import { useWorkout } from '@/features/workout/WorkoutProvider';
import { t } from '@/l10n';
import { launchScenario, scenarioPlate, scenarioTab } from '@/sample/scenario';

/** The five tabs, in the system's own tab bar, with the workout under way above it. */
export default function TabsLayout() {
  const { workout } = useWorkout();

  useEffect(() => {
    if (['workout', 'rest', 'keypad'].includes(launchScenario())) router.push('/workout');
    const plate = scenarioPlate(launchScenario());
    if (plate) {
      mealDraft.keep(plate);
      router.push('/meal');
    }
    const tab = scenarioTab(launchScenario());
    if (tab) router.navigate(`/${tab}`);
  }, []);

  return (
    <NativeTabs tintColor={Colors.accent} minimizeBehavior="onScrollDown" sidebarAdaptable>
      {workout ? (
        <NativeTabs.BottomAccessory>
          <WorkoutAccessory />
        </NativeTabs.BottomAccessory>
      ) : null}
      <NativeTabs.Trigger name="index">
        <NativeTabs.Trigger.Label>{t('tabToday')}</NativeTabs.Trigger.Label>
        <NativeTabs.Trigger.Icon sf={{ default: 'house', selected: 'house.fill' }} md="home" />
      </NativeTabs.Trigger>
      <NativeTabs.Trigger name="training">
        <NativeTabs.Trigger.Label>{t('tabTraining')}</NativeTabs.Trigger.Label>
        <NativeTabs.Trigger.Icon sf={{ default: 'dumbbell', selected: 'dumbbell.fill' }} md="fitness_center" />
      </NativeTabs.Trigger>
      <NativeTabs.Trigger name="nutrition">
        <NativeTabs.Trigger.Label>{t('tabNutrition')}</NativeTabs.Trigger.Label>
        <NativeTabs.Trigger.Icon sf={{ default: 'carrot', selected: 'carrot.fill' }} md="nutrition" />
      </NativeTabs.Trigger>
      <NativeTabs.Trigger name="progress">
        <NativeTabs.Trigger.Label>{t('tabProgress')}</NativeTabs.Trigger.Label>
        <NativeTabs.Trigger.Icon sf="chart.line.uptrend.xyaxis" md="trending_up" />
      </NativeTabs.Trigger>
      <NativeTabs.Trigger name="social">
        <NativeTabs.Trigger.Label>{t('tabSocial')}</NativeTabs.Trigger.Label>
        <NativeTabs.Trigger.Icon sf={{ default: 'person.2', selected: 'person.2.fill' }} md="group" />
      </NativeTabs.Trigger>
    </NativeTabs>
  );
}
