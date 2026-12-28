import {
  BottomSheet, Button, ContentUnavailableView, ContextMenu, DatePicker, DisclosureGroup, Group, HStack, Host, List, Picker, Section, Spacer, SwipeActions, Text, Toolbar,
  ToolbarItem,
} from '@expo/ui/swift-ui';
import {
  buttonStyle, datePickerStyle, fixedSize, foregroundStyle, labelsHidden, navigationBarTitleDisplayMode, navigationTitle, pickerStyle, presentationDetents,
  scrollIndicators, tag, tint,
} from '@expo/ui/swift-ui/modifiers';
import { router, useLocalSearchParams } from 'expo-router';
import { useEffect, useRef, useState } from 'react';

import { planDayTarget } from '@maths';

import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { newId } from '@/data/newId';
import { sources } from '@/data/sources';
import { CallToActionButton, ListRow, ListRowButton, RowValue } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors } from '@/design/tokens';
import { CardGrid, FootButton } from '@/design/views';
import { CardFace, cardRow } from '@/features/progress/MetricCard';
import { macroCard } from '@/features/progress/metrics';
import * as format from '@/format';
import { t } from '@/l10n';
import type { MealItem, MealLog } from '@/models/nutrition';
import { PathStack, usePath } from '@/navigation';

import { type AddMode, AddItemSheet, type PickToOpen } from './AddItemSheet';
import { type Scope, emptyMeal, mealsInScope, movedTo, totalsInScope } from './logMeal';
import { defaultFoodLog, macroOf, macros } from './mealDay';
import { mealDraft } from './mealDraft';
import { ItemAmount } from './MealItemAmountScreen';
import { allNutrientSections, nutrientBreakdown } from './nutrients';
import { itemAmount, itemDetail } from './text';
import { useFoodLog } from './useFoodLog';
import { useMealActions } from './useMealActions';

/** iOS drops a sheet asked for while the screen under it is still sliding in. */
const slideIn = 600;

type LoggerParams = {
  at?: string;
  /** How the picker first finds foods. */
  adds?: AddMode;
  says?: string;
  /** The id of a food or recipe the picker opens on, and how many of the recipe's servings. */
  food?: string;
  recipe?: string;
  servings?: string;
};

/** Builds a meal and logs it. What is on the plate is kept on the device until then. */
export function MealLoggerScreen() {
  const { uid } = useUserData();
  const { at, adds, says, food, recipe, servings } = useLocalSearchParams<LoggerParams>();
  const { log } = useMealActions();
  const settings = useFoodLog() ?? defaultFoodLog;
  const path = usePath<{ itemId: string }>();
  const [plate, setPlate] = useState(() => mealDraft.read(uid) ?? emptyMeal(uid, newId(), at ? new Date(Number(at)) : new Date()));
  // Two quick taps on + come before a render: each must see the other's food.
  const latest = useRef(plate);
  const [isAdding, setIsAdding] = useState(false);
  const isEmpty = plate.items.length === 0;
  const isLogging = useRef(false);

  const change = (changed: (current: MealLog) => MealLog) => {
    const next = changed(latest.current);
    latest.current = next;
    setPlate(next);
    mealDraft.keep(next);
  };
  const setItems = (changed: (items: MealItem[]) => MealItem[]) => change((current) => ({ ...current, items: changed(current.items) }));

  // Only the first time the picker opens: after that + is for another food.
  const [opensOnPick, setOpensOnPick] = useState<PickToOpen | undefined>(() =>
    food ? { of: 'food', id: food } : recipe ? { of: 'recipe', id: recipe, servings: Number(servings) || undefined } : undefined,
  );
  const opensPicker = useRef(isEmpty || opensOnPick !== undefined);
  useEffect(() => {
    if (!opensPicker.current) return;
    const timer = setTimeout(() => setIsAdding(true), slideIn);
    return () => clearTimeout(timer);
  }, []);

  /** Whether the logger closes once the picker over it has gone. */
  const leaves = useRef(false);
  const submit = async (item?: MealItem) => {
    if (isLogging.current) return;
    isLogging.current = true;
    // `item` isn't put on the plate first: after a failure, a second Log would add it twice.
    const isLogged = await log(item ? { ...plate, items: [...plate.items, item] } : plate);
    isLogging.current = false;
    if (!isLogged) return;
    mealDraft.clear(uid);
    if (!isAdding) return router.back();
    leaves.current = true;
    setIsAdding(false);
  };

  return (
    <Host style={{ flex: 1 }}>
      <BottomSheet
        isPresented={isAdding}
        onIsPresentedChange={setIsAdding}
        // Closing the picker over an empty plate leaves nothing to log.
        onDismiss={() => {
          setOpensOnPick(undefined);
          if (leaves.current || isEmpty) router.back();
        }}
        anchor={
          <PathStack
            path={path}
            render={({ itemId }) => {
              const item = plate.items.find((one) => one.itemId === itemId);
              return item ? (
                <ItemAmount
                  item={item}
                  onSave={(changed) => {
                    setItems((items) => items.map((one) => (one.itemId === itemId ? changed : one)));
                    path.pop();
                  }}
                />
              ) : null;
            }}>
            <Toolbar modifiers={[navigationTitle(t('addMealTitle')), navigationBarTitleDisplayMode('inline')]}>
              <FootButton button={<CallToActionButton label={t('addMealLog')} isDisabled={isEmpty} onPress={() => void submit()} />}>
                <List modifiers={[scrollIndicators('hidden')]}>
                  <Section>
                    <DatePicker
                      title={t('addMealTimeTitle')}
                      selection={plate.date}
                      displayedComponents={['date', 'hourAndMinute']}
                      onDateChange={(date) => change((current) => movedTo(current, date))}
                      modifiers={[datePickerStyle('compact')]}
                    />
                  </Section>
                  <Plate
                    items={plate.items}
                    onAdd={() => setIsAdding(true)}
                    onEdit={({ itemId }) => path.push({ itemId })}
                    onDelete={({ itemId }) => setItems((items) => items.filter((one) => one.itemId !== itemId))}
                  />
                  <Totals plate={plate} />
                </List>
              </FootButton>
              <Toolbar.Content>
                <ToolbarItem placement="cancellationAction">
                  <Button role="close" onPress={() => router.back()} />
                </ToolbarItem>
              </Toolbar.Content>
            </Toolbar>
          </PathStack>
        }>
        <Group modifiers={[presentationDetents(['large']), tint(Colors.accent)]}>
          <AddItemSheet
            opensOn={adds || undefined}
            opensWith={says}
            opensOnPick={isAdding ? opensOnPick : undefined}
            items={plate.items}
            settings={settings}
            onAdd={(item) => setItems((items) => [...items, item])}
            onLog={(item) => void submit(item)}
            onClose={() => setIsAdding(false)}
          />
        </Group>
      </BottomSheet>
    </Host>
  );
}

type PlateProps = { items: readonly MealItem[]; onAdd: () => void; onEdit: (item: MealItem) => void; onDelete: (item: MealItem) => void };

function Plate({ items, onAdd, onEdit, onDelete }: PlateProps) {
  if (items.length === 0) {
    return (
      <Section title={t('addMealPlate')}>
        <ContentUnavailableView
          title={t('addMealPlateEmpty')}
          systemImage={Symbol.meal}
          actions={
            <Button onPress={onAdd} modifiers={[buttonStyle('borderedProminent')]}>
              <Text modifiers={[foregroundStyle(Colors.onAccent)]}>{t('addMealAddFood')}</Text>
            </Button>
          }
        />
      </Section>
    );
  }
  return (
    <Section title={t('addMealPlate')}>
      {items.map((item) => {
        const remove = <Button label={t('nutritionDeleteItem')} systemImage={Symbol.delete} role="destructive" onPress={() => onDelete(item)} />;
        return (
          <SwipeActions key={item.itemId}>
            <ContextMenu>
              <ContextMenu.Trigger>
                <ListRowButton
                  title={item.displayName}
                  subtitle={itemDetail(item, { calories: true, macros: true, amount: false })}
                  detail={itemAmount(item)}
                  onPress={() => onEdit(item)}
                />
              </ContextMenu.Trigger>
              <ContextMenu.Items>
                <Button label={t('nutritionEditItem', { name: item.displayName })} systemImage={Symbol.edit} onPress={() => onEdit(item)} />
                {remove}
              </ContextMenu.Items>
            </ContextMenu>
            <SwipeActions.Actions edge="trailing" allowsFullSwipe={false}>
              {remove}
            </SwipeActions.Actions>
          </SwipeActions>
        );
      })}
      <Button label={t('addMealAddFood')} systemImage={Symbol.add} onPress={onAdd} />
    </Section>
  );
}

const scopes: { scope: Scope; title: 'addMealScopePlate' | 'addMealScopeDay' }[] = [
  { scope: 'plate', title: 'addMealScopePlate' },
  { scope: 'day', title: 'addMealScopeDay' },
];

/** What the plate comes to, alone or with the rest of its day, against the day's targets when there is a plan. */
function Totals({ plate }: { plate: MealLog }) {
  const { uid } = useUserData();
  const logged = valueOf(useLive(sources.meals(uid))) ?? [];
  const plan = valueOf(useLive(sources.dietPlan(uid)));
  const [scope, setScope] = useState<Scope>('plate');
  const [showsNutrients, setShowsNutrients] = useState(false);
  const eaten = totalsInScope(plate, logged, scope);
  const target = plan && planDayTarget(plan.days, plate.dayKey);
  const breakdown = nutrientBreakdown(mealsInScope(plate, logged, scope), allNutrientSections);
  const scopeName = t(scope === 'plate' ? 'addMealScopePlate' : 'addMealScopeDay');
  return (
    <>
      <Section
        header={
          <HStack>
            <Text>{t('tabNutrition')}</Text>
            <Spacer />
            <Picker label={t('tabNutrition')} selection={scope} onSelectionChange={setScope} modifiers={[pickerStyle('segmented'), labelsHidden(), fixedSize()]}>
              {scopes.map(({ scope: one, title }) => (
                <Text key={one} modifiers={[tag(one)]}>
                  {t(title)}
                </Text>
              ))}
            </Picker>
          </HStack>
        }>
        <CardGrid modifiers={cardRow}>
          {macros.map((macro) => (
            <CardFace key={macro} card={macroCard(macro, macroOf(macro, eaten), target && macroOf(macro, target), scopeName)} />
          ))}
        </CardGrid>
      </Section>
      {breakdown.length > 0 ? (
        <Section>
          <DisclosureGroup label={t('addMealShowAllNutrients')} isExpanded={showsNutrients} onIsExpandedChange={setShowsNutrients}>
            {breakdown.flatMap(({ lines }) =>
              lines.map(({ key, name, value, unit }) => <ListRow key={key} title={t(name)} accessory={<RowValue>{format.nutrient(value, unit)}</RowValue>} />),
            )}
          </DisclosureGroup>
        </Section>
      ) : null}
    </>
  );
}
