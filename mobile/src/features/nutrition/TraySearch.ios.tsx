import { Button, Divider, HStack, Image, Text, VStack } from '@expo/ui/swift-ui';
import { accessibilityAddTraits, accessibilityHidden, background, buttonStyle, contentShape, foregroundStyle, frame, padding, shapes } from '@expo/ui/swift-ui/modifiers';
import { Fragment, type ReactNode, useDeferredValue } from 'react';

import { ListRow, QuietButton } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, Ink, Radius, Spacing, Type } from '@/design/tokens';
import { t } from '@/l10n';

import { findFoods, findRecipes } from './foodLibrary';
import type { FoodLog } from './mealDay';
import { notYetKept } from './openFoodFacts';
import { type Pick, asFoods, asRecipes, foodsIn, pickKey, pickName, recipesIn } from './portions';
import { itemDetail } from './text';
import { onPlate } from './tray';
import { useOnlineFoods } from './useOnlineFoods';
import type { Tray } from './useTray';
import type { TrayEstimates } from './useTrayEstimates';
import { Problem, Waiting } from './Waiting';

/** The most matches of a kind listed. */
const mostMatches = 20;

type TraySearchProps = {
  tray: Tray;
  settings: FoodLog;
  estimates: TrayEstimates;
  typed: string;
  /** Once a food is picked, or a description's are on the plate: the field empties for the next. */
  onFound: () => void;
};

/** Foods that match what is typed, the user's own first, or an estimate of a meal in their own words. Before anything is typed, what was eaten lately. */
export function TraySearch({ tray, settings, estimates, typed, onFound }: TraySearchProps) {
  const query = useDeferredValue(typed.trim());
  const { showBrandedFoods, showOpenFoodFactsFoods } = settings;
  const foods = foodsIn(tray.picks);
  const online = useOnlineFoods(query, showOpenFoodFactsFoods);
  const rowsOf = (picks: readonly Pick[]) => picks.map((pick) => (
    <FoundRow
      key={pickKey(pick)}
      tray={tray}
      settings={settings}
      pick={pick}
      onPress={() => {
        tray.togglePick(pick);
        onFound();
      }}
    />
  ));
  if (!query) return tray.recent.length > 0 ? <Found title={t('addMealRecent')} rows={rowsOf(tray.recent)} /> : <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary)]}>{t('traySearchHint')}</Text>;

  const own = [...asFoods(findFoods(foods, query, showBrandedFoods).slice(0, mostMatches)), ...asRecipes(findRecipes(recipesIn(tray.picks), query).slice(0, mostMatches))];
  const found = online.status === 'found' ? notYetKept(online.foods, foods).filter(({ brandName }) => showBrandedFoods || !brandName) : [];
  const { wordsState } = estimates;
  const estimate = async () => {
    if (await estimates.describe(typed)) onFound();
  };
  return (
    <>
      {own.length > 0 ? <Found title={t('trayYours')} rows={rowsOf(own)} /> : null}
      {online.status === 'searching' ? (
        <Found title={t('addMealOpenFoodFacts')} rows={[<Waiting key="waiting" text={t('addMealSearching')} />]} />
      ) : online.status === 'failed' ? (
        <Found title={t('addMealOpenFoodFacts')} rows={[<Problem key="problem" text={t('addMealSearchFailed')} />, <QuietButton key="retry" label={t('tryAgainButton')} onPress={online.retry} />]} />
      ) : found.length > 0 ? (
        <Found title={t('addMealOpenFoodFacts')} rows={rowsOf(asFoods(found))} />
      ) : own.length === 0 ? (
        <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary)]}>{t('searchNoResults', { query })}</Text>
      ) : null}
      <Found
        title={t('trayDescribed')}
        rows={[
          wordsState.status === 'asking' ? (
            <Waiting key="asking" text={t('aiScanAnalyzing')} />
          ) : (
            <Button key="estimate" onPress={() => void estimate()} modifiers={[buttonStyle('plain')]}>
              <HStack modifiers={[contentShape(shapes.rectangle())]}>
                <ListRow title={t('trayEstimate', { words: query })} subtitle={t('trayEstimateDetail')} systemImage={Symbol.coach} />
              </HStack>
            </Button>
          ),
          ...(wordsState.status === 'idle' || wordsState.status === 'asking'
            ? []
            : [<Problem key="problem" text={wordsState.status === 'offline' ? `${t('offlineTitle')}. ${t('offlineMessage')}` : t(wordsState.status === 'found' ? 'describeNoFoodsMessage' : 'describeFailed')} />]),
        ]}
      />
    </>
  );
}

const Found = ({ title, rows }: { title: string; rows: readonly ReactNode[] }) => (
  <VStack alignment="leading" spacing={Spacing.s}>
    <Text modifiers={[Type.tabSection, foregroundStyle(Ink.primary), accessibilityAddTraits(['isHeader'])]}>{title}</Text>
    <VStack alignment="leading" spacing={Spacing.m} modifiers={[padding({ all: Spacing.l }), frame({ maxWidth: Infinity, alignment: 'leading' }), background(Colors.surface, shapes.roundedRectangle({ cornerRadius: Radius.xl }))]}>
      {rows.map((row, place) => (
        <Fragment key={place}>
          {place > 0 ? <Divider /> : null}
          {row}
        </Fragment>
      ))}
    </VStack>
  </VStack>
);

function FoundRow({ tray, settings, pick, onPress }: { tray: Tray; settings: FoodLog; pick: Pick; onPress: () => void }) {
  const isOn = onPlate(tray.plate.items, pickKey(pick)) !== undefined;
  const name = pickName(pick);
  const { imageUrl } = pick.of === 'food' ? pick.food : pick.recipe;
  const detail = itemDetail(tray.asItem(pick), { calories: settings.showCaloriesInLogger, macros: settings.showMacrosInLogger, amount: settings.showPortionInLogger });
  return (
    <Button onPress={onPress} modifiers={[buttonStyle('plain'), ...(isOn ? [accessibilityAddTraits(['isSelected'])] : [])]}>
      <HStack spacing={Spacing.m} modifiers={[contentShape(shapes.rectangle())]}>
        <Image systemName={isOn ? Symbol.success : Symbol.notDone} modifiers={[Type.key, foregroundStyle(isOn ? Ink.primary : Ink.tertiary), accessibilityHidden(true)]} />
        <ListRow title={name} subtitle={detail || undefined} picture={settings.showFoodImageInLogger ? { name, image: imageUrl } : undefined} />
      </HStack>
    </Button>
  );
}
