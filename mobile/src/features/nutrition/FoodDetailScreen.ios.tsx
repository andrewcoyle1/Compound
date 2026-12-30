import { ContentUnavailableView, List, Section, Text, Toolbar } from '@expo/ui/swift-ui';
import { navigationBarTitleDisplayMode, navigationTitle } from '@expo/ui/swift-ui/modifiers';

import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { LoadFailure } from '@/data/LoadFailure';
import { sources } from '@/data/sources';
import { CallToActionButton, ListRow, LoadingView, RowValue } from '@/design/components';
import { HeroPicture } from '@/design/RemotePicture';
import { Symbol } from '@/design/symbols';
import { Type } from '@/design/tokens';
import { FootButton } from '@/design/views';
import * as format from '@/format';
import { t } from '@/l10n';
import type { Food } from '@/models/nutrition';

import { DeleteFood } from '@/features/library/DeleteMenu';
import { FavoriteButton } from './FavoriteButton';
import { foodNutrients } from './foodNutrients';
import { useLogMeal } from './useLogMeal';

/** One of the user's foods, and what is in 100 g of it. It can be logged from here. */
export function FoodDetailScreen({ foodId }: { foodId: string }) {
  const { uid } = useUserData();
  const foods = useLive(sources.foods(uid));
  const logMeal = useLogMeal();
  const food = valueOf(foods)?.find(({ ingredientId }) => ingredientId === foodId);
  return (
    <Toolbar modifiers={[navigationTitle(food?.name ?? ''), navigationBarTitleDisplayMode('inline')]}>
      {food ? (
        <FootButton button={<CallToActionButton label={t('addMealLog')} onPress={() => logMeal(new Date(), { of: 'food', id: foodId })} />}>
          <FoodDetail food={food} />
        </FootButton>
      ) : foods.status === 'failed' ? (
        <LoadFailure title={t('foodsLoadFailure')} />
      ) : foods.status === 'loading' ? (
        <LoadingView />
      ) : (
        <ContentUnavailableView title={t('foodDetailMissing')} systemImage={Symbol.food} />
      )}
      {food ? (
        <Toolbar.Content>
          <DeleteFood food={food} />
          <FavoriteButton list="favouriteFoodIds" id={foodId} />
        </Toolbar.Content>
      ) : null}
    </Toolbar>
  );
}

function FoodDetail({ food: { imageUrl, brandName, description, nutrients, dateCreated } }: { food: Food }) {
  const about = [brandName, description].filter(Boolean).join('\n');
  return (
    <List>
      {imageUrl ? (
        <Section>
          <HeroPicture url={imageUrl} />
        </Section>
      ) : null}
      {about ? (
        <Section>
          <Text modifiers={[Type.rowDetail]}>{about}</Text>
        </Section>
      ) : null}
      {foodNutrients(nutrients).map(({ title, lines }) => (
        <Section key={title} title={t(title)}>
          {lines.map(({ key, name, unit }) => {
            const value = nutrients[key];
            return <ListRow key={key} title={t(name)} accessory={<RowValue>{value === undefined ? format.placeholder : format.nutrient(value, unit)}</RowValue>} />;
          })}
        </Section>
      ))}
      <Section>
        <ListRow title={t('foodDetailDateCreated')} accessory={<RowValue>{format.date(dateCreated)}</RowValue>} />
      </Section>
    </List>
  );
}

