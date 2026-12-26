import { Button, ToolbarItem } from '@expo/ui/swift-ui';
import { labelStyle } from '@expo/ui/swift-ui/modifiers';

import { Symbol } from '@/design/symbols';
import { t } from '@/l10n';
import { useNavigation } from '@/navigation';

/** Every tab's way to the user's own profile, and through it to Settings. */
export function ProfileButton() {
  const { push } = useNavigation();
  return (
    <ToolbarItem placement="topBarTrailing">
      <Button label={t('profileTitle')} systemImage={Symbol.profile} onPress={() => push({ screen: 'profile' })} modifiers={[labelStyle('iconOnly')]} />
    </ToolbarItem>
  );
}
