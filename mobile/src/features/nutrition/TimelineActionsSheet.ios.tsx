import { Button, DatePicker, List, NavigationStack, Section, Text, Toolbar, ToolbarItem } from '@expo/ui/swift-ui';
import { datePickerStyle, disabled, navigationBarTitleDisplayMode, navigationTitle } from '@expo/ui/swift-ui/modifiers';
import { useState } from 'react';

import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { sources } from '@/data/sources';
import { addDays, dayKeyOf, startOfDay } from '@/day';
import { ToggleRow } from '@/design/rows';
import { Symbol } from '@/design/symbols';
import { foodLog } from '@/features/settings/documents';
import { useSettings } from '@/features/settings/useSettings';
import * as format from '@/format';
import { t } from '@/l10n';

import { mealsOnDay } from './mealDay';
import { useMealActions } from './useMealActions';

/** Copies or clears the day the timeline shows, and hides parts of it. */
export function TimelineActionsSheet({ day, onClose }: { day: string; onClose: () => void }) {
  const { uid } = useUserData();
  const { copyDay, clearDay } = useMealActions();
  const { settings, change } = useSettings(foodLog);
  const meals = mealsOnDay(valueOf(useLive(sources.meals(uid))) ?? [], day);
  const isEmpty = meals.length === 0;
  // The day after, since the usual copy is "same as yesterday".
  const [copyTo, setCopyTo] = useState(() => addDays(day, 1));
  const closeAfter = (action: Promise<boolean>) => void action.then((isDone) => isDone && onClose());

  return (
    <NavigationStack>
      <Toolbar modifiers={[navigationTitle(t('timelineActionsTitle')), navigationBarTitleDisplayMode('inline')]}>
        <List>
          <Section title={format.date(startOfDay(day))} footer={isEmpty ? <Text>{t('timelineNoMeals')}</Text> : undefined}>
            <DatePicker
              title={t('timelineCopyTo')}
              selection={startOfDay(copyTo)}
              displayedComponents={['date']}
              onDateChange={(date) => setCopyTo(dayKeyOf(date))}
              modifiers={[datePickerStyle('compact'), disabled(isEmpty)]}
            />
            <Button label={t('timelineCopyDay')} systemImage={Symbol.duplicate} onPress={() => closeAfter(copyDay(meals, copyTo))} modifiers={[disabled(isEmpty)]} />
            <Button label={t('timelineClearDay')} systemImage={Symbol.delete} role="destructive" onPress={() => closeAfter(clearDay(meals))} modifiers={[disabled(isEmpty)]} />
          </Section>
          {settings ? (
            <Section>
              <ToggleRow title={t('timelineHideFoodDetails')} isOn={settings.hideFoodDetails} onChange={(hideFoodDetails) => change({ hideFoodDetails })} />
              <ToggleRow title={t('timelineHideEmptyHours')} isOn={settings.hideEmptyHours} onChange={(hideEmptyHours) => change({ hideEmptyHours })} />
            </Section>
          ) : null}
        </List>
        <Toolbar.Content>
          <ToolbarItem placement="cancellationAction">
            <Button role="close" onPress={onClose} />
          </ToolbarItem>
        </Toolbar.Content>
      </Toolbar>
    </NavigationStack>
  );
}
