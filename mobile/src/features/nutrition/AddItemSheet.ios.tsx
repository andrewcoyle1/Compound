import { Button, ContentUnavailableView, HStack, List, Picker, ScrollView, Section, Text, Toolbar, ToolbarItem, VStack, useNativeState } from '@expo/ui/swift-ui';
import {
  accessibilityAddTraits, buttonStyle, foregroundStyle, navigationBarTitleDisplayMode, navigationTitle, padding, pickerStyle, scrollDismissesKeyboard,
  scrollIndicators, searchable, tag,
} from '@expo/ui/swift-ui/modifiers';
import * as Haptics from 'expo-haptics';
import { useDeferredValue, useEffect, useMemo, useRef, useState } from 'react';

import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { LoadFailure } from '@/data/LoadFailure';
import { newId } from '@/data/newId';
import { sources } from '@/data/sources';
import { BarChip, CallToActionButton, LoadingView, type SymbolName, bareRow } from '@/design/components';
import { picked } from '@/design/picked';
import { Symbol } from '@/design/symbols';
import { Colors, Spacing, Type } from '@/design/tokens';
import { FootButton, TopBar } from '@/design/views';
import { type MessageKey, t } from '@/l10n';
import type { MealItem, MealLog } from '@/models/nutrition';
import { PathStack, usePath } from '@/navigation';

import { AmountForm } from './AmountForm';
import { CreateFoodSheet } from './CreateFoodSheet';
import { CreateRecipeSheet } from './CreateRecipeSheet';
import { DescribeMeal } from './DescribeMeal';
import { type EstimateActions, Problem, Waiting } from './EstimateSection';
import { estimatedFood, estimatedItem } from './foodEstimates';
import { findFoods, findRecipes } from './foodLibrary';
import { FoodPickRow } from './FoodPickRow';
import { FoodScanner } from './FoodScanner';
import type { FoodLog } from './mealDay';
import { MealPhoto } from './MealPhoto';
import { notYetKept } from './openFoodFacts';
import { type Amount, type Pick, addedCount, baseUnit, defaultPortion, favorites, pickId, pickName, pickedItem, recentPicks, servingUnits, usualAmounts } from './portions';
import { QuickAddForm } from './QuickAddForm';
import { unitName } from './text';
import { useKeepFood } from './useKeepFood';
import { useOnlineFoods } from './useOnlineFoods';

export type AddMode = 'search' | 'quickAdd' | 'scan' | 'library' | 'photo' | 'describe';
const modes: { mode: AddMode; title: MessageKey; symbol: SymbolName }[] = [
  { mode: 'search', title: 'addMealModeSearch', symbol: Symbol.search },
  { mode: 'quickAdd', title: 'addMealModeQuickAdd', symbol: Symbol.calories },
  { mode: 'scan', title: 'addMealModeBarcode', symbol: Symbol.barcode },
  { mode: 'library', title: 'addMealModeLibrary', symbol: Symbol.library },
  { mode: 'photo', title: 'addMealModeAi', symbol: Symbol.camera },
  { mode: 'describe', title: 'addMealModeDescribe', symbol: Symbol.describe },
];

/** The most matches of a kind listed. */
const mostMatches = 20;

type AddItemSheetProps = {
  items: readonly MealItem[];
  settings: FoodLog;
  onAdd: (item: MealItem) => void;
  /** Logs the plate, with `item` when one is given. */
  onLog: (item?: MealItem) => void;
  onClose: () => void;
  opensOn?: AddMode;
  /** A meal in words, for the picker opened to describe one. */
  opensWith?: string;
  /** One of the user's own foods or recipes, for the picker opened to log it. */
  opensOnPick?: PickToOpen;
};
export type PickToOpen = { of: Pick['of']; id: string; /** How many of a recipe's servings; else what is usual. */ servings?: number };

/** What the amount screen is open on. */
type Opened = { pick: Pick; at: Amount; /** An AI's estimate isn't a food of the user's. */ isEstimate?: boolean };

/** Finds foods and recipes for the plate, or takes figures typed in. It stays open, so several can be added. */
export function AddItemSheet(props: AddItemSheetProps) {
  const { uid } = useUserData();
  const keep = useKeepFood();
  const path = usePath<number>();
  /** Foods found online and estimates are in no list to find them in again, so each is held as it is opened. */
  const opened = useRef<Opened[]>([]);
  const open = (next: Opened) => path.push(opened.current.push(next) - 1);
  const [creating, setCreating] = useState<Pick['of']>();
  const stopCreating = () => setCreating(undefined);
  const foods = useLive(sources.foods(uid));
  const recipes = useLive(sources.recipes(uid));
  const picks: Pick[] = [
    ...(valueOf(foods) ?? []).map((food) => ({ of: 'food', food }) as const),
    ...(valueOf(recipes) ?? []).map((recipe) => ({ of: 'recipe', recipe }) as const),
  ];

  const logged = useLive(sources.meals(uid));
  const meals = valueOf(logged);
  const usualOf = useMemo(() => usualAmounts(meals ?? []), [meals]);
  const isLoading = foods.status === 'loading' || recipes.status === 'loading';

  const { opensOnPick } = props;
  const hasOpenedOnPick = useRef(false);
  const isReadyToOpen = opensOnPick !== undefined && !isLoading && logged.status !== 'loading';
  useEffect(() => {
    if (!isReadyToOpen || !opensOnPick || hasOpenedOnPick.current) return;
    hasOpenedOnPick.current = true;
    const pick = picks.find((one) => one.of === opensOnPick.of && pickId(one) === opensOnPick.id);
    if (pick) open({ pick, at: opensOnPick.servings ? { value: opensOnPick.servings } : usualOf(pick) });
  });

  const stack = (
    <PathStack
      path={path}
      render={(index) => {
        const one = opened.current[index];
        if (!one) return null;
        const { pick, at, isEstimate } = one;
        const keepPicked = () => !isEstimate && pick.of === 'food' && keep(pick.food);
        return (
          <AmountForm
            title={pickName(pick)}
            opensAt={at}
            unitName={pick.of === 'food' ? baseUnit(pick.food) : unitName('serving')}
            units={pick.of === 'food' ? servingUnits(pick.food) : []}
            itemOf={(amount) => pickedItem(pick, amount, newId())}
            actions={{
              onAdd(item) {
                keepPicked();
                added(props.onAdd, item);
                path.pop();
              },
              onLog(item) {
                keepPicked();
                props.onLog(item);
              },
            }}
          />
        );
      }}>
      <Toolbar modifiers={[navigationTitle(t('addMealPickerTitle')), navigationBarTitleDisplayMode('inline')]}>
        {foods.status === 'failed' ? (
          <LoadFailure title={t('foodsLoadFailure')} />
        ) : isLoading ? (
          <LoadingView />
        ) : (
          <AddModes {...props} picks={picks} meals={meals ?? []} usualOf={usualOf} isCovered={path.path.length > 0 || creating !== undefined} onOpen={open} onCreate={setCreating} />
        )}
        <Toolbar.Content>
          <ToolbarItem placement="cancellationAction">
            <Button role="close" onPress={props.onClose} />
          </ToolbarItem>
        </Toolbar.Content>
      </Toolbar>
    </PathStack>
  );
  return (
    <CreateFoodSheet
      isPresented={creating === 'food'}
      onClose={stopCreating}
      onAdd={(food) => added(props.onAdd, pickedItem({ of: 'food', food }, defaultPortion({ of: 'food', food }), newId()))}>
      <CreateRecipeSheet isPresented={creating === 'recipe'} onClose={stopCreating}>
        {stack}
      </CreateRecipeSheet>
    </CreateFoodSheet>
  );
}

function added(onAdd: (item: MealItem) => void, item: MealItem) {
  void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
  onAdd(item);
}

type AddModesProps = Omit<AddItemSheetProps, 'onClose'> & {
  picks: readonly Pick[];
  meals: readonly MealLog[];
  usualOf: (pick: Pick) => Amount;
  /** Whether another screen is over this one, so the camera needn't run. */
  isCovered: boolean;
  onOpen: (opened: Opened) => void;
  onCreate: (of: Pick['of']) => void;
};

function AddModes({ picks, meals, usualOf, items, settings, isCovered, opensOn = 'search', opensWith, onAdd, onLog, onOpen, onCreate }: AddModesProps) {
  const [mode, setMode] = useState(opensOn);
  /** Counts what quick add has added, so its form starts again after each. */
  const [quickAdds, setQuickAdds] = useState(0);

  const keep = useKeepFood();
  const quickAdd = (pick: Pick) => {
    if (pick.of === 'food') keep(pick.food);
    added(onAdd, pickedItem(pick, usualOf(pick), newId()));
  };
  const open = (pick: Pick) => (settings.quickAddEnabled && pick.of === 'food' ? quickAdd(pick) : onOpen({ pick, at: usualOf(pick) }));
  const estimates: EstimateActions = {
    onOpen: (estimate) => onOpen({ pick: { of: 'food', food: estimatedFood(estimate, newId(), new Date()) }, at: { value: estimate.amountGrams }, isEstimate: true }),
    onAddAll: (all) => {
      void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
      for (const estimate of all) onAdd(estimatedItem(estimate, newId));
    },
  };
  const list: PickListProps = {
    settings,
    items,
    usualOf,
    onPress: open,
    onQuickAdd: quickAdd,
  };
  const content =
    mode === 'quickAdd' ? (
      <QuickAddForm
        key={quickAdds}
        onAdd={(item) => {
          added(onAdd, item);
          setQuickAdds((count) => count + 1);
        }}
        onLog={onLog}
      />
    ) : mode === 'search' ? (
      <SearchList {...list} picks={picks} meals={meals} />
    ) : mode === 'scan' ? (
      <FoodScanner {...list} foods={foodsIn(picks)} isCovered={isCovered} />
    ) : mode === 'photo' ? (
      <MealPhoto {...estimates} />
    ) : mode === 'describe' ? (
      <DescribeMeal {...estimates} opensWith={opensWith} />
    ) : (
      <LibraryList {...list} picks={picks} onCreate={onCreate} />
    );

  return (
    <TopBar
      bar={
        <ScrollView axes="horizontal" modifiers={[scrollIndicators('hidden')]}>
          <HStack spacing={Spacing.s} modifiers={[padding({ horizontal: Spacing.l, bottom: Spacing.s })]}>
            {modes.map(({ mode: one, title, symbol }) => (
              <Button key={one} onPress={picked(() => setMode(one))} modifiers={[buttonStyle('plain'), ...(one === mode ? [accessibilityAddTraits(['isSelected'])] : [])]}>
                <BarChip title={t(title)} systemImage={symbol} isActive={one === mode} />
              </Button>
            ))}
          </HStack>
        </ScrollView>
      }>
      {/* Quick add has its own Log, which takes what is typed with it. */}
      {mode === 'quickAdd' ? content : <FootButton button={items.length > 0 ? <LogPlate count={items.length} onPress={() => onLog()} /> : undefined}>{content}</FootButton>}
    </TopBar>
  );
}

const LogPlate = ({ count, onPress }: { count: number; onPress: () => void }) => (
  <CallToActionButton onPress={onPress}>
    <VStack spacing={0}>
      <Text modifiers={[Type.rowTitle]}>{t('addMealLog')}</Text>
      <Text modifiers={[Type.label, foregroundStyle(Colors.onAccent)]}>{t('addMealOnPlate', { count })}</Text>
    </VStack>
  </CallToActionButton>
);

export type PickListProps = {
  settings: FoodLog;
  items: readonly MealItem[];
  /** The amount a row shows and + adds. */
  usualOf: (pick: Pick) => Amount;
  onPress: (pick: Pick) => void;
  onQuickAdd: (pick: Pick) => void;
};

function PickSection({ title, picks, settings, items, usualOf, onPress, onQuickAdd }: PickListProps & { title: string; picks: readonly Pick[] }) {
  if (picks.length === 0) return null;
  return (
    <Section title={title}>
      {picks.map((pick) => (
        <FoodPickRow
          key={`${pick.of} ${pickId(pick)}`}
          pick={pick}
          at={usualOf(pick)}
          settings={settings}
          added={addedCount(items, pick)}
          onPress={() => onPress(pick)}
          onQuickAdd={() => onQuickAdd(pick)}
        />
      ))}
    </Section>
  );
}

const NoResults = ({ query }: { query: string }) => (
  <Section>
    <ContentUnavailableView title={t('searchNoResults', { query })} systemImage={Symbol.search} description={t('searchNoResultsMessage')} />
  </Section>
);

const foodsIn = (picks: readonly Pick[]) => picks.flatMap((pick) => (pick.of === 'food' ? [pick.food] : []));
const recipesIn = (picks: readonly Pick[]) => picks.flatMap((pick) => (pick.of === 'recipe' ? [pick.recipe] : []));
const asFoods = (foods: ReturnType<typeof foodsIn>): Pick[] => foods.map((food) => ({ of: 'food', food }));
const asRecipes = (recipes: ReturnType<typeof recipesIn>): Pick[] => recipes.map((recipe) => ({ of: 'recipe', recipe }));

/** What was eaten lately, and the user's foods and recipes and Open Food Facts' that match a search. */
function SearchList({ picks, meals, ...list }: PickListProps & { picks: readonly Pick[]; meals: readonly MealLog[] }) {
  const { showBrandedFoods, showOpenFoodFactsFoods } = list.settings;
  const text = useNativeState('');
  const [typed, setTyped] = useState('');
  const query = useDeferredValue(typed.trim());
  const recent = recentPicks(meals, foodsIn(picks), recipesIn(picks));
  const foods = query ? asFoods(findFoods(foodsIn(picks), query, showBrandedFoods).slice(0, mostMatches)) : [];
  const recipes = query ? asRecipes(findRecipes(recipesIn(picks), query).slice(0, mostMatches)) : [];
  const search = useOnlineFoods(query, showOpenFoodFactsFoods);
  const online = search.status === 'found' ? notYetKept(search.foods, foodsIn(picks)).filter(({ brandName }) => showBrandedFoods || !brandName) : [];
  return (
    <List modifiers={[scrollDismissesKeyboard('immediately'), searchable(text, { placement: 'navigationBarDrawer', prompt: t('addMealSearchPrompt'), onChange: setTyped })]}>
      {query ? (
        <>
          <PickSection {...list} title={t('addMealMyFoods')} picks={foods} />
          <PickSection {...list} title={t('addMealMyRecipes')} picks={recipes} />
          <PickSection {...list} title={t('addMealOpenFoodFacts')} picks={asFoods(online)} />
          {search.status === 'searching' ? (
            <Section title={t('addMealOpenFoodFacts')}>
              <Waiting text={t('addMealSearching')} />
            </Section>
          ) : search.status === 'failed' ? (
            <Section title={t('addMealOpenFoodFacts')}>
              <Problem text={t('addMealSearchFailed')} />
              <Button label={t('tryAgainButton')} onPress={search.retry} />
            </Section>
          ) : foods.length + recipes.length + online.length === 0 ? (
            <NoResults query={query} />
          ) : null}
        </>
      ) : recent.length > 0 ? (
        <PickSection {...list} title={t('addMealRecent')} picks={recent} />
      ) : (
        <Section>
          <ContentUnavailableView
            title={t('addMealSearchEmptyTitle')}
            systemImage={Symbol.search}
            description={t(showOpenFoodFactsFoods ? 'addMealSearchEmptyMessage' : 'addMealSearchOwnMessage')}
          />
        </Section>
      )}
    </List>
  );
}

type Shelf = 'recipes' | 'foods' | 'favorites';
const shelves = {
  recipes: { title: 'addMealLibraryRecipes', filter: 'addMealFilterRecipes', emptyTitle: 'recipesEmptyTitle', emptyMessage: 'recipesEmptyMessage', symbol: Symbol.recipe },
  foods: { title: 'addMealLibraryFoods', filter: 'addMealFilterFoods', emptyTitle: 'addMealLibraryEmptyTitle', emptyMessage: 'addMealLibraryEmptyMessage', symbol: Symbol.food },
  favorites: { title: 'addMealLibraryFavorites', filter: 'addMealFilterFavorites', emptyTitle: 'addMealNoFavoritesTitle', emptyMessage: 'addMealNoFavoritesMessage', symbol: Symbol.favorite },
} as const satisfies Record<Shelf, Record<'title' | 'filter' | 'emptyTitle' | 'emptyMessage', MessageKey> & { symbol: SymbolName }>;

/** Everything the user has saved. */
function LibraryList({ picks, onCreate, ...list }: PickListProps & { picks: readonly Pick[]; onCreate: (of: Pick['of']) => void }) {
  const { favouriteFoodIds, favouriteRecipeIds, showBrandedFoods } = list.settings;
  const [shelf, setShelf] = useState<Shelf>('foods');
  const text = useNativeState('');
  const [typed, setTyped] = useState('');
  const query = typed.trim();
  const foods =
    shelf === 'foods' ? asFoods(findFoods(foodsIn(picks), query, showBrandedFoods)) : shelf === 'favorites' ? favorites(asFoods(foodsIn(picks)), favouriteFoodIds, query) : [];
  const recipes =
    shelf === 'recipes' ? asRecipes(findRecipes(recipesIn(picks), query)) : shelf === 'favorites' ? favorites(asRecipes(recipesIn(picks)), favouriteRecipeIds, query) : [];
  const { filter, emptyTitle, emptyMessage, symbol } = shelves[shelf];
  return (
    <List modifiers={[scrollDismissesKeyboard('immediately'), searchable(text, { placement: 'navigationBarDrawer', prompt: t(filter), onChange: setTyped })]}>
      <Section>
        <Picker label={t('addMealModeLibrary')} selection={shelf} onSelectionChange={setShelf} modifiers={[pickerStyle('segmented'), ...bareRow]}>
          {(Object.keys(shelves) as Shelf[]).map((one) => (
            <Text key={one} modifiers={[tag(one)]}>
              {t(shelves[one].title)}
            </Text>
          ))}
        </Picker>
      </Section>
      {shelf === 'favorites' || query ? null : (
        <Section>
          <Button label={t(shelf === 'foods' ? 'foodsCreate' : 'recipesCreate')} systemImage={Symbol.add} onPress={() => onCreate(shelf === 'foods' ? 'food' : 'recipe')} />
        </Section>
      )}
      <PickSection {...list} title={t('addMealLibraryRecipes')} picks={recipes} />
      <PickSection {...list} title={t('addMealLibraryFoods')} picks={foods} />
      {foods.length + recipes.length > 0 ? null : query ? (
        <NoResults query={query} />
      ) : (
        <Section>
          <ContentUnavailableView title={t(emptyTitle)} systemImage={symbol} description={t(emptyMessage)} />
        </Section>
      )}
    </List>
  );
}
