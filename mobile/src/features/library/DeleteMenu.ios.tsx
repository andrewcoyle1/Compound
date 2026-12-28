import { Button, Menu, ToolbarItem } from '@expo/ui/swift-ui';
import { labelStyle } from '@expo/ui/swift-ui/modifiers';

import { confirmed } from '@/confirm';
import { track } from '@/data/analytics';
import { useUserData } from '@/data/LiveProvider';
import { paths } from '@/data/sources';
import { reportError } from '@/data/store';
import { Symbol } from '@/design/symbols';
import { t } from '@/l10n';
import type { Food, RecipeTemplate } from '@/models/nutrition';
import type { Exercise } from '@/models/training';
import { useNavigation } from '@/navigation';
import { tellFailure } from '@/tellFailure';

type DeleteMenuProps = { label: string; options: string; path: string; message: string; failure: string; /** What analytics calls it. */ event: string };

/** Deletes a food, recipe or exercise, once confirmed, and closes its screen. For a screen's toolbar. */
function DeleteMenu({ label, options, path, message, failure, event }: DeleteMenuProps) {
  const { store } = useUserData();
  const { pop } = useNavigation();
  const remove = async () => {
    if (!(await confirmed(label, message, t('foodDetailDeleteConfirm')))) return;
    try {
      await store.delete(path);
      track(event);
      pop();
    } catch (error) {
      reportError(`Could not delete ${path}`, error);
      tellFailure(failure, t('foodDetailDeleteFailedMessage'));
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
  return <DeleteMenu label={t('foodDetailDelete')} options={t('foodDetailOptions')} path={`${paths.foods(uid)}/${ingredientId}`} message={t('foodDetailDeleteMessage', { name })} failure={t('foodDetailDeleteFailed')} event="FoodDetailView_Delete_Success" />;
}

export function DeleteRecipe({ recipe: { recipeId, authorId, name } }: { recipe: RecipeTemplate }) {
  const { uid } = useUserData();
  if (authorId !== uid) return null;
  return <DeleteMenu label={t('recipeDetailDelete')} options={t('recipeDetailOptions')} path={`${paths.recipes(uid)}/${recipeId}`} message={t('foodDetailDeleteMessage', { name })} failure={t('recipeDetailDeleteFailed')} event="RecipeDetailView_Delete_Success" />;
}

/** The exercises that come with the app are everyone's. A workout done with it keeps its sets. */
export function DeleteExercise({ exercise: { id, authorId, name, isSystemExercise } }: { exercise: Exercise }) {
  const { uid } = useUserData();
  if (authorId !== uid || isSystemExercise) return null;
  return (
    <DeleteMenu
      label={t('exerciseDeleteTitle')}
      options={t('exerciseOptions')}
      path={`${paths.exercises}/${id}`}
      message={t('exerciseDeleteMessage', { name })}
      failure={t('exerciseDeleteFailed')}
      event="ExerciseModelDetailView_DeleteExercise_Success"
    />
  );
}
