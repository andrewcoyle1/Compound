import { BottomSheet, Button, ContentUnavailableView, DatePicker, Group, HStack, Host, Image, List, Menu, Picker, ScrollView, Section, Spacer, Text, VStack } from '@expo/ui/swift-ui';
import {
  accessibilityAddTraits, accessibilityHidden, accessibilityLabel, accessibilityValue, aspectRatio, background, buttonStyle, clipShape, contentShape, datePickerStyle, fixedSize, foregroundStyle, frame,
  lineLimit, minimumScaleFactor, pickerStyle, presentationDetents, resizable, scrollClipDisabled, scrollIndicators, shapes, tag, tint,
} from '@expo/ui/swift-ui/modifiers';
import { useLocalSearchParams } from 'expo-router';
import { type ReactNode, useEffect, useRef, useState } from 'react';

import { LoadFailure } from '@/data/LoadFailure';
import { ListRow, LoadingView, QuietButton, RowValue, bareRow } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, ControlSize, Ink, Radius, Spacing, Travel, TraySize, Type } from '@/design/tokens';
import { Lift, PlateGrid, TrayScreen } from '@/design/views';
import * as format from '@/format';
import { mealNames } from '@/features/today/momentText';
import type { MealName } from '@/features/today/moments';
import { type MessageKey, t } from '@/l10n';
import type { MealItem } from '@/models/nutrition';
import { SheetPage } from '@/navigation';
import { useTour } from '@/sample/useTour';

import { AddItemSheet, type SheetMode } from './AddItemSheet';
import { RoundButton } from './DayFoot';
import { type Scope, withAmount } from './logMeal';
import { type FoodLog, defaultFoodLog } from './mealDay';
import { allNutrientSections, nutrientBreakdown } from './nutrients';
import { foodKey, pickId } from './portions';
import { isTaken, nudged, onPlate } from './tray';
import { AmountFoot, type SearchFieldRef, TrayFoot } from './TrayFoot';
import { TraySearch } from './TraySearch';
import { FoodTile, UsualMealCard, amountSpot } from './TrayTiles';
import { useFoodLog } from './useFoodLog';
import type { AddMode } from './useLogMeal';
import { type Tray, useTray } from './useTray';
import { type TrayEstimates, useTrayEstimates } from './useTrayEstimates';
import { Problem, Waiting } from './Waiting';

/** iOS drops a sheet, or the camera, asked for while the screen under it is still coming in. */
const comesIn = 600;

type LoggerParams = {
  /** How it first finds food, when not by its tiles, and a meal already described. */
  adds?: AddMode;
  says?: string;
  /** The id of a food or recipe to put on the plate, and how many of the recipe's servings. */
  food?: string;
  recipe?: string;
  servings?: string;
};
type OpenSheet = SheetMode | 'time' | 'nutrients';

const usualTitles: Record<MealName, MessageKey> = { breakfast: 'trayYourBreakfasts', lunch: 'trayYourLunches', dinner: 'trayYourDinners', snack: 'trayYourSnacks' };

/**
 * Builds a meal and logs it: whole meals the user has had before, then foods, all on one screen over what the day would
 * have left. What is on the plate is kept on the device until then.
 */
export function MealLoggerScreen() {
  const { adds, says, food, recipe, servings } = useLocalSearchParams<LoggerParams>();
  const settings = useFoodLog() ?? defaultFoodLog;
  const tray = useTray();
  const estimates = useTrayEstimates(tray);
  const { plate } = tray;

  const search = useRef<SearchFieldRef>(null);
  const [typed, setTyped] = useState('');
  const [isTyping, setIsTyping] = useState(false);
  const isSearching = isTyping || typed !== '';
  const type = (text: string) => {
    if (text !== typed) estimates.forgetWords();
    setTyped(text);
  };

  /** The food whose amount is being changed, as it was when that began. */
  const [editing, setEditing] = useState<{ key: string; item: MealItem }>();
  const [returns, setReturns] = useState<Record<string, number>>({});
  const edit = (key: string, item = tray.itemOf(key)) => item && setEditing({ key, item });
  const stopEditing = () => {
    if (editing) setReturns((known) => ({ ...known, [editing.key]: (known[editing.key] ?? 0) + 1 }));
    setEditing(undefined);
  };

  const [sheet, setSheet] = useState<OpenSheet>('time');
  const [isSheetOpen, setIsSheetOpen] = useState(false);
  const open = (next: OpenSheet) => {
    setSheet(next);
    setIsSheetOpen(true);
  };
  /** A food picked in the sheet, whose amount is changed once that has gone. */
  const editsNext = useRef<string>(undefined);

  const isReady = tray.status === 'ready';
  const hasBegun = useRef(false);
  const begin = () => {
    const asked = food ? { of: 'food', id: food } : recipe ? { of: 'recipe', id: recipe } : undefined;
    if (asked) {
      const pick = tray.picks.find((one) => one.of === asked.of && pickId(one) === asked.id);
      if (pick) edit(tray.bringPick(pick, Number(servings) || undefined));
    } else if (adds === 'scan' || adds === 'library' || adds === 'quickAdd') open(adds);
    else if (adds === 'photo') estimates.photograph();
    else if (adds === 'search') search.current?.focus();
    else if (adds === 'describe') {
      search.current?.type(says ?? '');
      if (says) void estimates.describe(says).then((isFound) => isFound && search.current?.clear(true));
      else search.current?.focus();
    }
  };
  useEffect(() => {
    if (!isReady || hasBegun.current) return;
    const timer = setTimeout(() => {
      hasBegun.current = true;
      begin();
    }, comesIn);
    return () => clearTimeout(timer);
  });

  const [first] = tray.dinners;
  const tour = first?.items[0];
  useTour('logMealMotion', [
    [2500, () => first && tray.take(first)],
    [5000, () => tour && nudge(tray, foodKey(tour), 1)],
    [7000, () => tour && edit(foodKey(tour))],
    [9500, stopEditing],
    [11_500, () => search.current?.focus()],
    [13_000, () => search.current?.type('Ban')],
    [15_000, () => {
      const banana = tray.picks.find((pick) => pickId(pick) === 'sample-food-banana');
      if (banana) tray.togglePick(banana);
      search.current?.clear(true);
    }],
    [17_500, () => void tray.submit()],
  ]);

  return (
    <Host style={{ flex: 1 }}>
      <BottomSheet
        isPresented={isSheetOpen}
        onIsPresentedChange={setIsSheetOpen}
        onDismiss={() => {
          if (editsNext.current) edit(editsNext.current);
          editsNext.current = undefined;
        }}
        anchor={
          <TrayScreen
            page={isSearching ? 'search' : 'pick'}
            isLeaving={tray.isLeaving}
            footHolds={editing ? 'amount' : isSearching ? 'search' : 'pick'}
            header={<Header tray={tray} onOpen={open} />}
            foot={
              editing ? (
                <AmountFoot key={`amount ${editing.key}`} tray={tray} settings={settings} editing={editing} onDone={stopEditing} />
              ) : (
                <TrayFoot
                  key="tray"
                  tray={tray}
                  settings={settings}
                  isSearching={isSearching}
                  search={search}
                  onType={type}
                  onFocusChange={setIsTyping}
                  onScan={() => open('scan')}
                  onPhotograph={estimates.photograph}
                />
              )
            }>
            {tray.status === 'failed' ? (
              <LoadFailure title={t('foodsLoadFailure')} />
            ) : !isReady ? (
              <LoadingView />
            ) : isSearching && !editing ? (
              <TraySearch tray={tray} settings={settings} estimates={estimates} typed={typed} onFound={() => search.current?.clear()} />
            ) : (
              <Offered tray={tray} settings={settings} estimates={estimates} returns={returns} onEdit={(key) => edit(key)} />
            )}
          </TrayScreen>
        }>
        <Group modifiers={[presentationDetents(sheet === 'time' ? ['medium', 'large'] : ['large']), tint(Colors.accent)]}>
          {sheet === 'time' ? (
            <SheetPage title={t('addMealTimeTitle')} onClose={() => setIsSheetOpen(false)}>
              <List>
                <DatePicker title={t('addMealTimeTitle')} selection={plate.date} displayedComponents={['date', 'hourAndMinute']} onDateChange={tray.moveTo} modifiers={[datePickerStyle('graphical')]} />
              </List>
            </SheetPage>
          ) : sheet === 'nutrients' ? (
            <Nutrients tray={tray} onClose={() => setIsSheetOpen(false)} />
          ) : (
            <AddItemSheet
              key={sheet}
              mode={sheet}
              tray={tray}
              settings={settings}
              onEdit={(key) => {
                editsNext.current = key;
                setIsSheetOpen(false);
              }}
              onClose={() => setIsSheetOpen(false)}
            />
          )}
        </Group>
      </BottomSheet>
    </Host>
  );
}

function nudge(tray: Tray, key: string, by: 1 | -1) {
  const item = tray.itemOf(key);
  if (!item) return;
  const amount = nudged(item.amount, item.unit, by);
  if (amount > 0) tray.setItem(withAmount(item, amount));
  else tray.remove(key);
}

/** Which meal it is, when, and the less usual ways to fill it. */
const Header = ({ tray: { name, plate, leave }, onOpen }: { tray: Tray; onOpen: (sheet: OpenSheet) => void }) => (
  <HStack spacing={Spacing.s}>
    <Text modifiers={[Type.display, foregroundStyle(Ink.primary), lineLimit(1), minimumScaleFactor(0.6), accessibilityAddTraits(['isHeader'])]}>{t(mealNames[name])}</Text>
    <Button onPress={() => onOpen('time')} modifiers={[buttonStyle('plain'), accessibilityLabel(t('addMealTimeTitle')), accessibilityValue(format.time(plate.date))]}>
      <HStack spacing={Spacing.xs} modifiers={[frame({ minHeight: ControlSize.row }), contentShape(shapes.rectangle()), fixedSize()]}>
        <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary)]}>{format.time(plate.date)}</Text>
        <Image systemName={Symbol.choose} modifiers={[Type.label, foregroundStyle(Ink.secondary)]} />
      </HStack>
    </Button>
    <Spacer minLength={0} />
    <Menu
      label={
        <HStack modifiers={[frame({ width: ControlSize.row, height: ControlSize.row }), background(Colors.secondaryFill, shapes.circle()), accessibilityLabel(t('programMore'))]}>
          <Image systemName={Symbol.more} modifiers={[Type.rowTitle, foregroundStyle(Ink.primary)]} />
        </HStack>
      }>
      <Button label={t('addMealModeLibrary')} systemImage={Symbol.library} onPress={() => onOpen('library')} />
      <Button label={t('addMealModeQuickAdd')} systemImage={Symbol.calories} onPress={() => onOpen('quickAdd')} />
      <Button label={t('trayNutrients')} systemImage={Symbol.nutrition} onPress={() => onOpen('nutrients')} />
    </Menu>
    <RoundButton label={t('socialClose')} systemImage={Symbol.close} onPress={leave} />
  </HStack>
);

type OfferedProps = { tray: Tray; settings: FoodLog; estimates: TrayEstimates; returns: Record<string, number>; onEdit: (key: string) => void };

/** What there is to pick with one tap: usual meals, usual foods, and what was eaten lately. */
function Offered({ tray, settings, estimates, returns, onEdit }: OfferedProps) {
  const { plate, dinners, dealt } = tray;
  const usual = tray.usual.map((pick) => tray.asItem(pick));
  const lately = tray.lately.map((pick) => tray.asItem(pick));
  const has = (items: readonly MealItem[]) => (item: MealItem) => onPlate(items, foodKey(item)) !== undefined;
  const isOffered = has([...usual, ...lately]);
  const brought = tray.brought.filter((item) => !isOffered(item));
  // Below the usual foods, so nothing moves under the finger that picked the meal.
  const others = tray.dinnerFoods.filter((item) => !isOffered(item) && !has(brought)(item));

  const tilesOf = (items: readonly MealItem[]) => (
    <PlateGrid>
      {items.map((item) => {
        const key = foodKey(item);
        const on = onPlate(plate.items, key);
        return (
          <FoodTile
            key={key}
            item={on ?? item}
            isOn={on !== undefined}
            settings={settings}
            delay={Math.max(0, dealt.indexOf(key)) * Travel.deal}
            returns={returns[key] ?? 0}
            spot={amountSpot(key)}
            onToggle={() => tray.toggle(on ?? item)}
            onNudge={(by) => nudge(tray, key, by)}
            onEdit={() => onEdit(key)}
          />
        );
      })}
    </PlateGrid>
  );
  const hasMeals = dinners.length > 0;
  const isNew = !hasMeals && usual.length + lately.length + brought.length === 0 && !estimates.photo;
  return (
    <>
      {estimates.photo ? <Photo photo={estimates.photo} estimates={estimates} /> : null}
      {brought.length > 0 ? <Offer title={t('trayAdded')}>{tilesOf(brought)}</Offer> : null}
      {hasMeals ? (
        <Offer title={t(usualTitles[tray.name])}>
          <ScrollView axes="horizontal" modifiers={[scrollIndicators('hidden'), scrollClipDisabled()]}>
            <HStack spacing={Spacing.s} modifiers={[fixedSize({ horizontal: false, vertical: true })]}>
              {dinners.map((meal) => (
                <UsualMealCard key={meal.key} meal={meal} isOn={isTaken(plate.items, meal)} settings={settings} onPress={() => tray.take(meal)} />
              ))}
            </HStack>
          </ScrollView>
        </Offer>
      ) : null}
      {usual.length + others.length > 0 ? <Offer title={t(hasMeals ? 'trayOrPickFoods' : 'trayPickFoods')}>{tilesOf([...usual, ...others])}</Offer> : null}
      {lately.length > 0 ? <Offer title={t('trayLately')}>{tilesOf(lately)}</Offer> : null}
      {isNew ? <ContentUnavailableView title={t('trayNewTitle')} systemImage={Symbol.meal} description={t('trayNewMessage')} /> : null}
    </>
  );
}

const Offer = ({ title, children }: { title: string; children: ReactNode }) => (
  <VStack alignment="leading" spacing={Spacing.s}>
    <Text modifiers={[Type.tabSection, foregroundStyle(Ink.primary), accessibilityAddTraits(['isHeader'])]}>{title}</Text>
    {children}
  </VStack>
);

/** A photo of the meal, shrunk in from the camera's, over what was made of it. */
function Photo({ photo, estimates: { photoState, photograph, take } }: { photo: string; estimates: TrayEstimates }) {
  return (
    <VStack alignment="leading" spacing={Spacing.m}>
      <Lift key={photo} from="screen">
        <Image
          uiImage={photo}
          modifiers={[
            resizable(), aspectRatio({ contentMode: 'fill' }), frame({ minWidth: 0, maxWidth: Infinity, minHeight: TraySize.photo, maxHeight: TraySize.photo }), clipShape('roundedRectangle', Radius.xl), accessibilityHidden(true),
          ]}
        />
      </Lift>
      {photoState.status === 'found' ? (
        <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary)]}>
          {photoState.estimates.length > 0 ? t('trayPhotoFound', { count: photoState.estimates.length }) : `${t('aiScanNoFoodsTitle')}. ${t('aiScanNoFoodsMessage')}`}
        </Text>
      ) : photoState.status === 'offline' || photoState.status === 'failed' ? (
        <Problem text={t(photoState.status === 'offline' ? 'aiScanOffline' : 'aiScanFailed')} />
      ) : (
        <Waiting text={t('aiScanAnalyzing')} />
      )}
      <HStack spacing={Spacing.s}>
        <QuietButton label={t('aiScanRetake')} systemImage={Symbol.camera} onPress={photograph} />
        <QuietButton label={t('labelChooseFromLibrary')} systemImage={Symbol.photo} onPress={() => void take('library')} />
      </HStack>
    </VStack>
  );
}

const scopes: { scope: Scope; title: 'addMealScopePlate' | 'addMealScopeDay' }[] = [
  { scope: 'plate', title: 'addMealScopePlate' },
  { scope: 'day', title: 'addMealScopeDay' },
];

/** Every nutrient of the plate, alone or with the rest of its day. */
function Nutrients({ tray, onClose }: { tray: Tray; onClose: () => void }) {
  const [scope, setScope] = useState<Scope>('plate');
  const breakdown = nutrientBreakdown(tray.mealsIn(scope), allNutrientSections);
  return (
    <SheetPage title={t('trayNutrients')} onClose={onClose}>
      <List>
        <Section>
          <Picker label={t('tabNutrition')} selection={scope} onSelectionChange={setScope} modifiers={[pickerStyle('segmented'), ...bareRow]}>
            {scopes.map(({ scope: one, title }) => (
              <Text key={one} modifiers={[tag(one)]}>
                {t(title)}
              </Text>
            ))}
          </Picker>
        </Section>
        {breakdown.length > 0 ? (
          breakdown.map(({ title, lines }) => (
            <Section key={title} title={t(title)}>
              {lines.map(({ key, name, value, unit }) => (
                <ListRow key={key} title={t(name)} accessory={<RowValue>{format.nutrient(value, unit)}</RowValue>} />
              ))}
            </Section>
          ))
        ) : (
          <Section>
            <ContentUnavailableView title={t('addMealPlateEmpty')} systemImage={Symbol.meal} />
          </Section>
        )}
      </List>
    </SheetPage>
  );
}
