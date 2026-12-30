import { Button, ContentUnavailableView, List, Picker, Section, Text, useNativeState } from '@expo/ui/swift-ui';
import { pickerStyle, scrollDismissesKeyboard, searchable, tag } from '@expo/ui/swift-ui/modifiers';
import * as Haptics from 'expo-haptics';
import { useState } from 'react';

import { LoadFailure } from '@/data/LoadFailure';
import { LoadingView, type SymbolName, bareRow } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { type MessageKey, t } from '@/l10n';
import type { MealItem } from '@/models/nutrition';
import { SheetPage } from '@/navigation';

import { CreateFoodSheet } from './CreateFoodSheet';
import { CreateRecipeSheet } from './CreateRecipeSheet';
import { findFoods, findRecipes } from './foodLibrary';
import { FoodPickRow } from './FoodPickRow';
import { FoodScanner } from './FoodScanner';
import type { FoodLog } from './mealDay';
import { type Amount, type Pick, asFoods, asRecipes, favorites, foodsIn, pickId, pickKey, recipesIn } from './portions';
import { QuickAddForm } from './QuickAddForm';
import { onPlate } from './tray';
import type { Tray } from './useTray';

/** What the sheet over the logger can hold. Everything else is on the logger itself. */
export type SheetMode = 'scan' | 'library' | 'quickAdd';
const titles: Record<SheetMode, MessageKey> = { scan: 'createFoodScanBarcode', library: 'addMealModeLibrary', quickAdd: 'addMealModeQuickAdd' };

type AddItemSheetProps = {
  mode: SheetMode;
  tray: Tray;
  settings: FoodLog;
  /** Goes back to the logger to change the amount of a food just put on the plate. */
  onEdit: (key: string) => void;
  onClose: () => void;
};

/** Finds a food by its barcode or in the library, or takes figures typed in, for the plate. */
export function AddItemSheet({ mode, tray, settings, onEdit, onClose }: AddItemSheetProps) {
  const [creating, setCreating] = useState<Pick['of']>();
  const stopCreating = () => setCreating(undefined);
  const list: PickListProps = {
    settings,
    items: tray.plate.items,
    usualOf: tray.usualOf,
    onPress(pick) {
      if (settings.quickAddEnabled && pick.of === 'food') return tray.togglePick(pick);
      onEdit(tray.bringPick(pick));
    },
    onQuickAdd: tray.togglePick,
  };
  return (
    <CreateFoodSheet isPresented={creating === 'food'} onClose={stopCreating} onAdd={(food) => tray.bringPick({ of: 'food', food })}>
      <CreateRecipeSheet isPresented={creating === 'recipe'} onClose={stopCreating}>
        <SheetPage title={t(titles[mode])} onClose={onClose}>
          {tray.status === 'failed' ? (
            <LoadFailure title={t('foodsLoadFailure')} />
          ) : tray.status === 'loading' ? (
            <LoadingView />
          ) : mode === 'scan' ? (
            <FoodScanner {...list} foods={foodsIn(tray.picks)} isCovered={creating !== undefined} />
          ) : mode === 'library' ? (
            <LibraryList {...list} picks={tray.picks} onCreate={setCreating} />
          ) : (
            <QuickAddForm
              onAdd={(item) => {
                tray.bring([item]);
                void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
                onClose();
              }}
            />
          )}
        </SheetPage>
      </CreateRecipeSheet>
    </CreateFoodSheet>
  );
}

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
          isAdded={onPlate(items, pickKey(pick)) !== undefined}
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
