import { Button, ContentUnavailableView, List, Section, Toolbar, ToolbarItem, useNativeState } from '@expo/ui/swift-ui';
import { buttonStyle, labelStyle, navigationBarTitleDisplayMode, navigationTitle, scrollIndicators, searchable } from '@expo/ui/swift-ui/modifiers';
import { type ReactNode, useState } from 'react';

import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { LoadFailure } from '@/data/LoadFailure';
import type { Live } from '@/data/live';
import { sources } from '@/data/sources';
import { ListRowButton, LoadingView, type SymbolName } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { t } from '@/l10n';
import { useNavigation } from '@/navigation';

import { CreateFoodSheet } from './CreateFoodSheet';
import { CreateRecipeSheet } from './CreateRecipeSheet';
import { findFoods, findRecipes } from './foodLibrary';
import { useFoodLog } from './useFoodLog';

/** The foods the user has made. */
export function FoodsScreen({ isCreating: opensCreating = false }: { isCreating?: boolean }) {
  const { uid } = useUserData();
  const { push } = useNavigation();
  const settings = useFoodLog();
  const foods = useLive(sources.foods(uid));
  const [isCreating, setIsCreating] = useState(opensCreating);
  return (
    <CreateFoodSheet isPresented={isCreating} onClose={() => setIsCreating(false)}>
      <LibraryScreen
        onCreate={() => setIsCreating(true)}
        title={t('foodsTitle')}
        items={foods}
        find={(all, query) => findFoods(all, query, settings?.showBrandedFoods)}
        row={({ ingredientId, name, brandName, description, imageUrl }) => (
          <ListRowButton
            key={ingredientId}
            title={name}
            subtitle={brandName || description || undefined}
            picture={settings?.showFoodImageInLogger ? { name, image: imageUrl } : undefined}
            onPress={() => push({ screen: 'foodDetail', foodId: ingredientId })}
          />
        )}
        searchPrompt={t('foodsFilter')}
        sectionTitle={t('foodsCustomFoods')}
        failure={t('foodsLoadFailure')}
        empty={{ title: t('foodsEmptyTitle'), message: t('foodsEmptyMessage'), create: t('foodsCreate'), symbol: Symbol.food }}
      />
    </CreateFoodSheet>
  );
}

/** The recipes the user has made. */
export function RecipesScreen({ isCreating: opensCreating = false }: { isCreating?: boolean }) {
  const { uid } = useUserData();
  const { push } = useNavigation();
  const settings = useFoodLog();
  const recipes = useLive(sources.recipes(uid));
  const [isCreating, setIsCreating] = useState(opensCreating);
  return (
    <CreateRecipeSheet isPresented={isCreating} onClose={() => setIsCreating(false)}>
      <LibraryScreen
        onCreate={() => setIsCreating(true)}
        title={t('recipesTitle')}
        items={recipes}
        find={findRecipes}
        row={({ recipeId, name, description, imageUrl }) => (
          <ListRowButton
            key={recipeId}
            title={name}
            subtitle={description || undefined}
            picture={settings?.showFoodImageInLogger ? { name, image: imageUrl } : undefined}
            onPress={() => push({ screen: 'recipeDetail', recipeId })}
          />
        )}
        searchPrompt={t('recipesFilter')}
        sectionTitle={t('recipesCustom')}
        failure={t('recipesLoadFailure')}
        empty={{ title: t('recipesEmptyTitle'), message: t('recipesEmptyMessage'), create: t('recipesCreate'), symbol: Symbol.recipe }}
      />
    </CreateRecipeSheet>
  );
}

type LibraryScreenProps<T> = {
  title: string;
  items: Live<T[]>;
  find: (items: readonly T[], query: string) => T[];
  row: (item: T) => ReactNode;
  searchPrompt: string;
  sectionTitle: string;
  onCreate: () => void;
  failure: string;
  empty: { title: string; message: string; create: string; symbol: SymbolName };
};

function LibraryScreen<T>({ title, onCreate, ...list }: LibraryScreenProps<T>) {
  return (
    <Toolbar modifiers={[navigationTitle(title), navigationBarTitleDisplayMode('inline')]}>
      <LibraryList {...list} onCreate={onCreate} />
      <Toolbar.Content>
        <ToolbarItem placement="topBarTrailing">
          <Button label={list.empty.create} systemImage={Symbol.add} onPress={onCreate} modifiers={[labelStyle('iconOnly')]} />
        </ToolbarItem>
      </Toolbar.Content>
    </Toolbar>
  );
}

function LibraryList<T>({ items, find, row, searchPrompt, sectionTitle, failure, empty, onCreate }: Omit<LibraryScreenProps<T>, 'title'>) {
  const text = useNativeState('');
  const [typed, setTyped] = useState('');
  const query = typed.trim();
  if (items.status === 'failed') return <LoadFailure title={failure} />;
  const all = valueOf(items);
  if (!all) return <LoadingView />;
  const found = find(all, query);
  if (found.length === 0 && !query) {
    return (
      <ContentUnavailableView
        title={empty.title}
        systemImage={empty.symbol}
        description={empty.message}
        actions={<Button label={empty.create} onPress={onCreate} modifiers={[buttonStyle('bordered')]} />}
      />
    );
  }
  return (
    <List modifiers={[scrollIndicators('hidden'), searchable(text, { placement: 'navigationBarDrawer', prompt: searchPrompt, onChange: setTyped })]}>
      {found.length > 0 ? (
        <Section title={query ? undefined : sectionTitle}>{found.map(row)}</Section>
      ) : (
        <Section>
          <ContentUnavailableView title={t('searchNoResults', { query })} systemImage={Symbol.search} description={t('searchNoResultsMessage')} />
        </Section>
      )}
    </List>
  );
}
