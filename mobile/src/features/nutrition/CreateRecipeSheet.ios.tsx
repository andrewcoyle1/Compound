import {
  BottomSheet, Button, ContentUnavailableView, Group, List, Section, SwipeActions, Text, TextField, Toolbar, ToolbarItem, useNativeState,
} from '@expo/ui/swift-ui';
import {
  accessibilityLabel, autocorrectionDisabled, environment, keyboardType, labelStyle, lineLimit, navigationBarTitleDisplayMode, navigationTitle,
  presentationDetents, scrollDismissesKeyboard, searchable, textInputAutocapitalization, tint,
} from '@expo/ui/swift-ui/modifiers';
import * as Haptics from 'expo-haptics';
import { type ReactNode, useRef, useState } from 'react';

import { confirmed } from '@/confirm';
import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { LoadFailure } from '@/data/LoadFailure';
import { track } from '@/data/analytics';
import { newId } from '@/data/newId';
import { paths, sources } from '@/data/sources';
import { reportError } from '@/data/store';
import { CallToActionButton, ListRowButton, LoadingView, QuietButton } from '@/design/components';
import { NumberField, RequiredHeader } from '@/design/fields';
import { PhotoSection } from '@/design/PhotoSection';
import { Symbol } from '@/design/symbols';
import { Colors } from '@/design/tokens';
import { FootButton, SheetLock } from '@/design/views';
import * as format from '@/format';
import { t } from '@/l10n';
import { type Food, type RecipeIngredient, recipeTemplate } from '@/models/nutrition';
import { PathStack, usePath } from '@/navigation';
import { tellFailure } from '@/tellFailure';
import { failureAdvice, useUpload } from '@/useUpload';

import { AmountForm } from './AmountForm';
import { CreateFoodSheet } from './CreateFoodSheet';
import {
  type RecipeForm, type Step, amountIn, createdRecipe, emptyRecipe, hasRecipeChanges, ingredientOf, isRecipeReady, moved, weighedTotal, withIngredient,
} from './createRecipe';
import { findFoods } from './foodLibrary';
import { FoodPickRow } from './FoodPickRow';
import { defaultFoodLog } from './mealDay';
import { baseUnit, defaultPortion, pickedItem, servingUnits } from './portions';
import { ingredientUnit } from './text';
import { useFoodLog } from './useFoodLog';

type CreateRecipeProps = { onClose: () => void };

/** Makes a recipe over the view given as `children`. */
export function CreateRecipeSheet({ isPresented, children, onClose }: CreateRecipeProps & { isPresented: boolean; children: ReactNode }) {
  return (
    <BottomSheet isPresented={isPresented} onIsPresentedChange={(isOpen) => !isOpen && onClose()} anchor={children}>
      <Group modifiers={[presentationDetents(['large']), tint(Colors.accent)]}>
        <CreateRecipe onClose={onClose} />
      </Group>
    </BottomSheet>
  );
}

type Pushed = { step: 'foods' } | { step: 'amount'; foodId: string } | { step: 'preparation' };

/** What it is made of, then how. */
function CreateRecipe({ onClose }: CreateRecipeProps) {
  const { uid, store } = useUserData();
  const [form, setForm] = useState(() => emptyRecipe(newId()));
  const path = usePath<Pushed>();
  const foods = valueOf(useLive(sources.foods(uid))) ?? [];
  const isSaving = useRef(false);
  const { isUploading, upload } = useUpload();
  const onChange = (change: Partial<RecipeForm> | ((current: RecipeForm) => Partial<RecipeForm>)) =>
    setForm((current) => ({ ...current, ...(typeof change === 'function' ? change(current) : change) }));
  const add = (ingredient: RecipeIngredient) => onChange(({ ingredients }) => ({ ingredients: withIngredient(ingredients, ingredient) }));

  const close = async () => {
    if (!hasRecipeChanges(form) || (await confirmed(t('createRecipeDiscardTitle'), undefined, t('createRecipeDiscard')))) onClose();
  };

  const create = async () => {
    if (!isRecipeReady(form) || isSaving.current) return;
    isSaving.current = true;
    try {
      const id = newId();
      const imageUrl = await upload(form.photo, `users/${uid}/recipes/${id}`);
      const recipe = createdRecipe(form, { id, uid, now: new Date(), imageUrl });
      if (!recipe) return;
      await store.merge(`${paths.recipes(uid)}/${recipe.recipeId}`, recipeTemplate.encode(recipe));
      void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
      track('RecipePreparationView_CreateRecipe_Success');
      onClose();
    } catch (error) {
      reportError('Could not create a recipe', error);
      tellFailure(t('recipePreparationFailed'), failureAdvice(error, t('mealDetailTryAgain')));
    } finally {
      isSaving.current = false;
    }
  };

  /** An ingredient carries its own food, so it can be changed after the food is deleted. */
  const foodOf = (foodId: string) => foods.find((food) => food.ingredientId === foodId) ?? form.ingredients.find(({ ingredient }) => ingredient.ingredientId === foodId)?.ingredient;

  return (
    <SheetLock isLocked={hasRecipeChanges(form)}>
      <PathStack
        path={path}
        render={(pushed) => {
          if (pushed.step === 'preparation') return <Preparation form={form} isUploading={isUploading} onChange={onChange} onCreate={() => void create()} />;
          if (pushed.step === 'foods') return <IngredientPicker ingredients={form.ingredients} onAdd={add} onOpen={(foodId) => path.push({ step: 'amount', foodId })} />;
          const food = foodOf(pushed.foodId);
          return food ? (
            <IngredientAmount
              food={food}
              ingredients={form.ingredients}
              onSave={(ingredient) => {
                add(ingredient);
                path.pop();
              }}
            />
          ) : null;
        }}>
        <Toolbar modifiers={[navigationTitle(t('createRecipeTitle')), navigationBarTitleDisplayMode('inline')]}>
          <FootButton button={<CallToActionButton label={t('createRecipeNext')} isDisabled={!isRecipeReady(form)} onPress={() => path.push({ step: 'preparation' })} />}>
            <List modifiers={[scrollDismissesKeyboard('interactively')]}>
              <Section header={<RequiredHeader title={t('createRecipeName')} />}>
                <TextField
                  placeholder={t('createRecipeNamePrompt')}
                  onTextChange={(name) => onChange({ name })}
                  modifiers={[textInputAutocapitalization('words'), accessibilityLabel(t('createRecipeName'))]}
                />
              </Section>
              <Section header={<RequiredHeader title={t('createRecipeServings')} />}>
                <TextField
                  placeholder={t('createRecipeServingsPrompt')}
                  onTextChange={(servings) => onChange({ servings })}
                  modifiers={[keyboardType('decimal-pad'), accessibilityLabel(t('createRecipeServings'))]}
                />
              </Section>
              <Ingredients
                ingredients={form.ingredients}
                onAdd={() => path.push({ step: 'foods' })}
                onOpen={(foodId) => path.push({ step: 'amount', foodId })}
                onDelete={(foodId) => onChange(({ ingredients }) => ({ ingredients: ingredients.filter(({ ingredient }) => ingredient.ingredientId !== foodId) }))}
              />
              <Section>
                <NumberField name={t('createRecipeTotalWeight')} onTextChange={(totalWeight) => onChange({ totalWeight })} unit="g" />
              </Section>
            </List>
          </FootButton>
          <Toolbar.Content>
            <ToolbarItem placement="cancellationAction">
              <Button role="close" onPress={() => void close()} />
            </ToolbarItem>
          </Toolbar.Content>
        </Toolbar>
      </PathStack>
    </SheetLock>
  );
}

type IngredientsProps = { ingredients: readonly RecipeIngredient[]; onAdd: () => void; onOpen: (foodId: string) => void; onDelete: (foodId: string) => void };

function Ingredients({ ingredients, onAdd, onOpen, onDelete }: IngredientsProps) {
  const weight = weighedTotal(ingredients);
  return (
    <Section title={t('createRecipeIngredients')} footer={weight === undefined ? undefined : <Text>{t('createRecipeIngredientsWeight', { weight: format.grams(weight) })}</Text>}>
      {ingredients.map(({ ingredient: { ingredientId, name, brandName }, amount, unit }) => (
        <SwipeActions key={ingredientId}>
          <ListRowButton title={name} subtitle={brandName} detail={ingredientUnit(amount, unit)} onPress={() => onOpen(ingredientId)} />
          <SwipeActions.Actions edge="trailing">
            <Button label={t('createRecipeRemoveIngredient', { name })} systemImage={Symbol.delete} role="destructive" onPress={() => onDelete(ingredientId)} modifiers={[labelStyle('iconOnly')]} />
          </SwipeActions.Actions>
        </SwipeActions>
      ))}
      <Button label={t('createRecipeAddIngredient')} systemImage={Symbol.add} onPress={onAdd} />
    </Section>
  );
}

type IngredientPickerProps = { ingredients: readonly RecipeIngredient[]; onAdd: (ingredient: RecipeIngredient) => void; onOpen: (foodId: string) => void };

/** The user's foods. It stays open, so several can be added. */
function IngredientPicker({ ingredients, onAdd, onOpen }: IngredientPickerProps) {
  const { uid } = useUserData();
  const foods = useLive(sources.foods(uid));
  const settings = useFoodLog() ?? defaultFoodLog;
  const [isCreating, setIsCreating] = useState(false);
  const text = useNativeState('');
  const [typed, setTyped] = useState('');
  const query = typed.trim();
  const all = valueOf(foods) ?? [];
  const found = findFoods(all, query, settings.showBrandedFoods);

  const addPortion = (food: Food) => {
    void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
    const pick = { of: 'food', food } as const;
    onAdd(ingredientOf(food, pickedItem(pick, defaultPortion(pick), '')));
  };

  return (
    <CreateFoodSheet isPresented={isCreating} onClose={() => setIsCreating(false)} onAdd={addPortion}>
      <Toolbar modifiers={[navigationTitle(t('createRecipeAddIngredient')), navigationBarTitleDisplayMode('inline')]}>
        {foods.status === 'failed' ? (
          <LoadFailure title={t('foodsLoadFailure')} />
        ) : foods.status === 'loading' ? (
          <LoadingView />
        ) : found.length === 0 && !query ? (
          <ContentUnavailableView
            title={t('foodsEmptyTitle')}
            systemImage={Symbol.food}
            description={t('foodsEmptyMessage')}
            actions={<QuietButton label={t('foodsCreate')} onPress={() => setIsCreating(true)} />}
          />
        ) : (
          <List modifiers={[scrollDismissesKeyboard('immediately'), searchable(text, { placement: 'navigationBarDrawer', prompt: t('foodsFilter'), onChange: setTyped })]}>
            {found.length > 0 ? (
              <Section title={query ? undefined : t('foodsCustomFoods')}>
                {found.map((food) => (
                  <FoodPickRow
                    at={defaultPortion({ of: 'food', food })}
                    key={food.ingredientId}
                    pick={{ of: 'food', food }}
                    settings={settings}
                    isAdded={amountIn(ingredients, food.ingredientId) !== undefined}
                    onPress={() => onOpen(food.ingredientId)}
                    // One that is in already opens, so its amount isn't put back to a portion.
                    onQuickAdd={() => (amountIn(ingredients, food.ingredientId) ? onOpen(food.ingredientId) : addPortion(food))}
                  />
                ))}
              </Section>
            ) : (
              <Section>
                <ContentUnavailableView title={t('searchNoResults', { query })} systemImage={Symbol.search} description={t('searchNoResultsMessage')} />
              </Section>
            )}
          </List>
        )}
        <Toolbar.Content>
          <ToolbarItem placement="topBarTrailing">
            <Button label={t('foodsCreate')} systemImage={Symbol.add} onPress={() => setIsCreating(true)} modifiers={[labelStyle('iconOnly')]} />
          </ToolbarItem>
        </Toolbar.Content>
      </Toolbar>
    </CreateFoodSheet>
  );
}

type IngredientAmountProps = { food: Food; ingredients: readonly RecipeIngredient[]; onSave: (ingredient: RecipeIngredient) => void };

function IngredientAmount({ food, ingredients, onSave }: IngredientAmountProps) {
  const pick = { of: 'food', food } as const;
  // As it was on opening: it changes as the screen closes.
  const [current] = useState(() => amountIn(ingredients, food.ingredientId));
  return (
    <AmountForm
      title={food.name}
      opensAt={current ?? defaultPortion(pick)}
      unitName={baseUnit(food)}
      units={servingUnits(food)}
      itemOf={(amount) => pickedItem(pick, amount, '')}
      onSave={(item) => onSave(ingredientOf(food, item))}
      saveLabel={current ? undefined : t('recipeIngredientAdd')}
    />
  );
}

type PreparationProps = { form: RecipeForm; isUploading: boolean; onChange: (change: Partial<RecipeForm> | ((current: RecipeForm) => Partial<RecipeForm>)) => void; onCreate: () => void };

function Preparation({ form, isUploading, onChange, onCreate }: PreparationProps) {
  const link = useNativeState(form.link);
  const [isEditing, setIsEditing] = useState(false);
  const setSteps = (change: (steps: Step[]) => Step[]) => onChange(({ steps }) => ({ steps: change(steps) }));
  return (
    <Toolbar modifiers={[navigationTitle(form.name.trim()), navigationBarTitleDisplayMode('inline')]}>
      <FootButton button={<CallToActionButton label={t(isUploading ? 'progressPhotosUploading' : 'recipePreparationCreate')} isDisabled={isUploading} onPress={onCreate} />}>
        <List modifiers={[scrollDismissesKeyboard('interactively'), environment('editMode', isEditing ? 'active' : 'inactive')]}>
          <PhotoSection title={t('recipePreparationPhoto')} url={form.photo} use="wide" isDisabled={isUploading} onChange={(photo) => onChange({ photo })} onRemove={() => onChange({ photo: undefined })} />
          <Section title={t('recipePreparationTiming')}>
            <NumberField name={t('recipePreparationPrepTime')} typed={form.prepMinutes} onTextChange={(prepMinutes) => onChange({ prepMinutes })} unit={t('recipePreparationMinutes')} />
            <NumberField name={t('recipePreparationCookTime')} typed={form.cookMinutes} onTextChange={(cookMinutes) => onChange({ cookMinutes })} unit={t('recipePreparationMinutes')} />
          </Section>
          <Section title={t('recipePreparationLink')}>
            <TextField
              text={link}
              placeholder={t('recipePreparationLinkPrompt')}
              onTextChange={(typed) => onChange({ link: typed })}
              modifiers={[keyboardType('url'), textInputAutocapitalization('never'), autocorrectionDisabled(), accessibilityLabel(t('recipePreparationLink'))]}
            />
          </Section>
          <Section title={t('recipePreparationSteps')}>
            <List.ForEach
              data={form.steps}
              keyExtractor={({ id }) => id}
              // A field holds its own text, so a row can't be used again for another step.
              recycling={false}
              onDelete={(gone) => setSteps((steps) => steps.filter((_, index) => !gone.includes(index)))}
              onMove={(from, to) => setSteps((steps) => moved(steps, from, to))}>
              {({ item: { id, text }, index }) => (
                <StepField
                  text={text}
                  label={t('recipePreparationStep', { number: index + 1 })}
                  onTextChange={(typed) => setSteps((steps) => steps.map((step) => (step.id === id ? { id, text: typed } : step)))}
                />
              )}
            </List.ForEach>
            <Button label={t('recipePreparationAddStep')} systemImage={Symbol.add} onPress={() => setSteps((steps) => [...steps, { id: newId(), text: '' }])} />
          </Section>
        </List>
      </FootButton>
      <Toolbar.Content>
        {form.steps.length > 0 ? (
          <ToolbarItem placement="topBarTrailing">
            <Button label={t(isEditing ? 'editorDone' : 'editorEdit')} onPress={() => setIsEditing(!isEditing)} />
          </ToolbarItem>
        ) : null}
      </Toolbar.Content>
    </Toolbar>
  );
}

function StepField({ text, label, onTextChange }: { text: string; label: string; onTextChange: (text: string) => void }) {
  const typed = useNativeState(text);
  return <TextField text={typed} axis="vertical" placeholder={label} onTextChange={onTextChange} modifiers={[lineLimit({ min: 2, max: 8 }), accessibilityLabel(label)]} />;
}
