import { DatePicker, Section } from '@expo/ui/swift-ui';
import { datePickerStyle, frame, labelsHidden } from '@expo/ui/swift-ui/modifiers';
import { useState } from 'react';

import { bareRow } from '@/design/components';
import { t } from '@/l10n';

import { birthday } from './birthday';

/** A list's section for a date of birth, up to today. */
export function BirthPicker({ date, onChange }: { date: Date; onChange: (date: Date) => void }) {
  const [range] = useState(() => {
    const now = new Date();
    return { start: new Date(now.getFullYear() - 120, now.getMonth(), now.getDate()), end: now };
  });
  return (
    <Section>
      <DatePicker
        title={t('onboardingDateOfBirth')}
        selection={date}
        range={range}
        displayedComponents={['date']}
        onDateChange={(picked) => onChange(birthday(picked))}
        modifiers={[datePickerStyle('wheel'), labelsHidden(), frame({ maxWidth: Infinity }), ...bareRow]}
      />
    </Section>
  );
}
