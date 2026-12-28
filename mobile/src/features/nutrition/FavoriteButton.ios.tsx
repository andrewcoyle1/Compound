import { Button, ToolbarItem } from '@expo/ui/swift-ui';
import { labelStyle } from '@expo/ui/swift-ui/modifiers';
import * as Haptics from 'expo-haptics';

import { track } from '@/data/analytics';
import { Symbol } from '@/design/symbols';
import { foodLog } from '@/features/settings/documents';
import { useSettings } from '@/features/settings/useSettings';
import { t } from '@/l10n';

/** Keeps a food or recipe among the logger's favorites. For a screen's toolbar. */
export function FavoriteButton({ list, id }: { list: 'favouriteFoodIds' | 'favouriteRecipeIds'; id: string }) {
  const { settings, change } = useSettings(foodLog);
  const ids = settings?.[list] ?? [];
  const isFavorite = ids.includes(id);
  const toggle = () => {
    if (!settings) return;
    change({ [list]: isFavorite ? ids.filter((one) => one !== id) : [...ids, id] });
    void Haptics.selectionAsync();
    track(`${list === 'favouriteFoodIds' ? 'FoodDetailView' : 'RecipeDetailView'}_Favourite_Success`, { favourite: !isFavorite });
  };
  return (
    <ToolbarItem placement="topBarTrailing">
      <Button
        label={t(isFavorite ? 'foodDetailRemoveFavorite' : 'foodDetailAddFavorite')}
        systemImage={isFavorite ? Symbol.isFavorite : Symbol.favorite}
        onPress={toggle}
        modifiers={[labelStyle('iconOnly')]}
      />
    </ToolbarItem>
  );
}
