import { ContentUnavailableView, Link, List, Section, Stepper, Text, Toolbar, VStack } from '@expo/ui/swift-ui';
import { foregroundStyle, navigationBarTitleDisplayMode, navigationTitle } from '@expo/ui/swift-ui/modifiers';
import { useState } from 'react';

import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { LoadFailure } from '@/data/LoadFailure';
import { sources } from '@/data/sources';
import { CallToActionButton, ListRow, LoadingView, RowValue } from '@/design/components';
import { HeroPicture } from '@/design/RemotePicture';
import { Symbol } from '@/design/symbols';
import { Ink, Spacing, Type } from '@/design/tokens';
import { FootButton } from '@/design/views';
import * as format from '@/format';
import { type MessageKey, formatNumber, t } from '@/l10n';
import type { NutrientKey, RecipeTemplate } from '@/models/nutrition';

import { DeleteRecipe } from '@/features/library/DeleteMenu';
import { FavoriteButton } from './FavoriteButton';
import { ingredientAmount, recipeNutrients, servings, servingsMade, webLink } from './foodLibrary';
import { ingredientUnit } from './text';
import { useLogMeal } from './useLogMeal';

/** One of the user's recipes, scaled to the servings chosen, which can be logged from here. */
export function RecipeDetailScreen({ recipeId }: { recipeId: string }) {
  const { uid } = useUserData();
  const recipes = useLive(sources.recipes(uid));
  const recipe = valueOf(recipes)?.find((one) => one.recipeId === recipeId);
  return (
    <Toolbar modifiers={[navigationTitle(recipe?.name ?? ''), navigationBarTitleDisplayMode('inline')]}>
      {recipe ? (
        <RecipeDetail recipe={recipe} />
      ) : recipes.status === 'failed' ? (
        <LoadFailure title={t('recipesLoadFailure')} />
      ) : recipes.status === 'loading' ? (
        <LoadingView />
      ) : (
        <ContentUnavailableView title={t('recipeDetailNotFound')} systemImage={Symbol.recipe} />
      )}
      {recipe ? (
        <Toolbar.Content>
          <DeleteRecipe recipe={recipe} />
          <FavoriteButton list="favouriteRecipeIds" id={recipeId} />
        </Toolbar.Content>
      ) : null}
    </Toolbar>
  );
}

const rows: { key: NutrientKey; name: MessageKey }[] = [
  { key: 'calories', name: 'recipeDetailCalories' },
  { key: 'protein', name: 'nutritionMacroProtein' },
  { key: 'carbs', name: 'nutritionMacroCarbs' },
  { key: 'fat_total', name: 'nutritionMacroFat' },
];

function RecipeDetail({ recipe }: { recipe: RecipeTemplate }) {
  const [count, setCount] = useState(servingsMade(recipe));
  const logMeal = useLogMeal();
  // It opens on all the recipe makes, which is seldom what one person ate.
  const isChosen = count !== servingsMade(recipe);
  const nutrients = recipeNutrients(recipe, count);
  const { imageUrl, description, ingredients, preparationSteps, prepTimeMins, cookTimeMins, sourceUrl } = recipe;
  const link = webLink(sourceUrl);
  const minutes = (value: number) => `${formatNumber(value)} ${t('recipePreparationMinutes')}`;
  return (
    <FootButton button={<CallToActionButton label={t('addMealLog')} onPress={() => logMeal(new Date(), { of: 'recipe', id: recipe.recipeId, servings: isChosen ? count : undefined })} />}>
      <List>
        {imageUrl ? (
          <Section>
            <HeroPicture url={imageUrl} />
          </Section>
        ) : null}
        {description ? (
          <Section>
            <Text modifiers={[Type.rowDetail]}>{description}</Text>
          </Section>
        ) : null}
        <Section title={t('recipeDetailServings')}>
          <Stepper
            label={t('recipeDetailServingCount', { servings: formatNumber(count, 1), count })}
            value={count}
            step={servings.step}
            min={servings.fewest}
            max={servings.most}
            onValueChange={setCount}
          />
          {rows.map(({ key, name }) => {
            const value = nutrients[key];
            return (
              <ListRow
                key={key}
                title={t(name)}
                accessory={<RowValue>{value === undefined ? format.placeholder : key === 'calories' ? format.kcal(value) : format.grams(value)}</RowValue>}
              />
            );
          })}
        </Section>
        <Section title={t('recipeDetailIngredients')}>
          {ingredients.map((one, index) => (
            <ListRow
              key={`${one.ingredient.ingredientId} ${index}`}
              title={one.ingredient.name}
              subtitle={one.ingredient.description || undefined}
              accessory={<RowValue>{ingredientUnit(ingredientAmount(recipe, one, count), one.unit)}</RowValue>}
            />
          ))}
        </Section>
        {prepTimeMins || cookTimeMins ? (
          <Section title={t('recipePreparationTiming')}>
            {prepTimeMins ? <ListRow title={t('recipePreparationPrepTime')} accessory={<RowValue>{minutes(prepTimeMins)}</RowValue>} /> : null}
            {cookTimeMins ? <ListRow title={t('recipePreparationCookTime')} accessory={<RowValue>{minutes(cookTimeMins)}</RowValue>} /> : null}
          </Section>
        ) : null}
        {link ? (
          <Section title={t('recipePreparationLink')}>
            <Link label={link.label} destination={link.url} />
          </Section>
        ) : null}
        {preparationSteps.length > 0 ? (
          <Section title={t('recipePreparationSteps')}>
            {preparationSteps.map((step, index) => (
              <VStack key={index} alignment="leading" spacing={Spacing.xxs}>
                <Text modifiers={[Type.label, foregroundStyle(Ink.secondary)]}>{t('recipePreparationStep', { number: index + 1 })}</Text>
                <Text>{step}</Text>
              </VStack>
            ))}
          </Section>
        ) : null}
      </List>
    </FootButton>
  );
}
