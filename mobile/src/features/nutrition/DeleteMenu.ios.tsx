import { Button, Menu, ToolbarItem } from '@expo/ui/swift-ui';
import { labelStyle } from '@expo/ui/swift-ui/modifiers';
import { Alert } from 'react-native';

import { confirmed } from '@/confirm';
import { useUserData } from '@/data/LiveProvider';
import { paths } from '@/data/sources';
import { reportError } from '@/data/store';
import { Symbol } from '@/design/symbols';
import { t } from '@/l10n';
import type { Food, RecipeTemplate } from '@/models/nutrition';
import { useNavigation } from '@/navigation';

type DeleteMenuProps = { label: string; options: string; path: string; name: string; failure: string };

/** Deletes a food or recipe, once confirmed, and closes its screen. For a screen's toolbar. */
function DeleteMenu({ label, options, path, name, failure }: DeleteMenuProps) {
  const { store } = useUserData();
  const { pop } = useNavigation();
  const remove = async () => {
    if (!(await confirmed(label, t('foodDetailDeleteMessage', { name }), t('foodDetailDeleteConfirm')))) return;
    try {
      await store.delete(path);
      pop();
    } catch (error) {
      reportError(`Could not delete ${path}`, error);
      Alert.alert(failure, t('foodDetailDeleteFailedMessage'));
    }
  };
  return (
    <ToolbarItem placement="topBarTrailing">
      <Menu label={options} systemImage={Symbol.more} modifiers={[labelStyle('iconOnly')]}>
        <Button label={label} systemImage={Symbol.delete} role="destructive" onPress={() => void remove()} />
      </Menu>
    </ToolbarItem>
  );
}

/** Only the user who made it can delete it. */
export function DeleteFood({ food: { ingredientId, authorId, name } }: { food: Food }) {
  const { uid } = useUserData();
  if (authorId !== uid) return null;
  return <DeleteMenu label={t('foodDetailDelete')} options={t('foodDetailOptions')} path={`${paths.foods(uid)}/${ingredientId}`} name={name} failure={t('foodDetailDeleteFailed')} />;
}

export function DeleteRecipe({ recipe: { recipeId, authorId, name } }: { recipe: RecipeTemplate }) {
  const { uid } = useUserData();
  if (authorId !== uid) return null;
  return <DeleteMenu label={t('recipeDetailDelete')} options={t('recipeDetailOptions')} path={`${paths.recipes(uid)}/${recipeId}`} name={name} failure={t('recipeDetailDeleteFailed')} />;
}
