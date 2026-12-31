import { router } from 'expo-router';
import { NativeTabs } from 'expo-router/native-tabs';
import { useEffect } from 'react';

import { Colors } from '@/design/tokens';
import { ActivityBanner } from '@/features/notifications/ActivityBanner';
import { HealthKeeper } from '@/features/health/useHealth';
import { NotificationKeeper } from '@/features/notifications/NotificationKeeper';
import { useInbox } from '@/features/notifications/useInbox';
import { CompanionKeeper } from '@/features/siri/CompanionKeeper';
import { StravaKeeper } from '@/features/strava/useStrava';
import { WorkoutAccessory } from '@/features/workout/WorkoutAccessory';
import { useTracker } from '@/features/workout/activeWorkout';
import { WorkoutKeeper } from '@/features/workout/WorkoutKeeper';
import { formatNumber, t } from '@/l10n';
import { launchScenario, openScenario, scenarioTab } from '@/sample/scenario';

export { ScreenError as ErrorBoundary } from '@/ScreenError';

/** The five tabs, in the system's own tab bar, with the workout under way above it. */
export default function TabsLayout() {
  const tracker = useTracker();
  const { tab: waiting } = useInbox();

  useEffect(() => {
    openScenario(launchScenario());
    const tab = scenarioTab(launchScenario());
    if (tab) router.navigate(`/${tab}`);
  }, []);

  return (
    <>
      <WorkoutKeeper />
      <NotificationKeeper />
      <HealthKeeper />
      <StravaKeeper />
      <CompanionKeeper />
      <NativeTabs tintColor={Colors.accent} minimizeBehavior="onScrollDown" sidebarAdaptable>
        {tracker ? (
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
          {waiting > 0 ? <NativeTabs.Trigger.Badge>{formatNumber(waiting)}</NativeTabs.Trigger.Badge> : null}
          <NativeTabs.Trigger.Icon sf={{ default: 'person.2', selected: 'person.2.fill' }} md="group" />
        </NativeTabs.Trigger>
      </NativeTabs>
      <ActivityBanner />
    </>
  );
}
