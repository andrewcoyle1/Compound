import { Button, ToolbarItem } from '@expo/ui/swift-ui';
import { accessibilityHint, labelStyle } from '@expo/ui/swift-ui/modifiers';

import type { CoachContext } from '@/data/coach';
import { Symbol } from '@/design/symbols';
import { t } from '@/l10n';
import { useNavigation } from '@/navigation';

import { useCoach } from './useCoach';

/** The way into the coach from a screen. It checks permission itself, so every way in behaves the same. */
export function useAskCoach() {
  const { present } = useNavigation();
  const { isOn } = useCoach();
  return { isOn, ask: (about: CoachContext) => present({ sheet: 'coach', about }) };
}

/** Nothing while the coach is switched off. */
export function AskCoachButton({ about, isIcon = false }: { about: CoachContext; isIcon?: boolean }) {
  const { isOn, ask } = useAskCoach();
  if (!isOn) return null;
  return (
    <Button label={t('coachAskCoach')} systemImage={Symbol.coach} onPress={() => ask(about)} modifiers={[accessibilityHint(t('coachAskCoachHint')), ...(isIcon ? [labelStyle('iconOnly')] : [])]} />
  );
}

/** The same in a screen's toolbar. */
export function AskCoachItem({ about }: { about: CoachContext }) {
  const { isOn } = useCoach();
  if (!isOn) return null;
  return (
    <ToolbarItem placement="topBarTrailing">
      <AskCoachButton about={about} isIcon />
    </ToolbarItem>
  );
}
