import * as Haptics from 'expo-haptics';
import { router, useLocalSearchParams } from 'expo-router';
import { useMemo, useRef, useState } from 'react';
import { useReducedMotion } from 'react-native-reanimated';

import { planDayTarget } from '@maths';

import { statusOf, useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { newId } from '@/data/newId';
import { sources } from '@/data/sources';
import type { MealItem, MealLog } from '@/models/nutrition';
import { scenarioTime } from '@/sample/scenario';
import { mealName } from '@/features/today/moments';

import { justLogged } from './justLogged';
import { type Scope, emptyMeal, mealsInScope, movedTo } from './logMeal';
import { totalsOf } from './mealDay';
import { mealDraft } from './mealDraft';
import { type Pick, foodKey, pickKey, pickedItem, recentPicks, usualAmounts } from './portions';
import { type UsualMeal, mostUsualFoods, onPlate, onceEach, put, taken, usualFoods, usualMeals, without } from './tray';
import { useKeepFood } from './useKeepFood';
import { useMealActions } from './useMealActions';

/** How long the logger's page takes to sink before the screen it is on fades. */
const sinks = 250;

/** What the logger has to offer, and the plate it fills. What is on that is kept on the device until it is logged. */
export function useTray() {
  const { uid } = useUserData();
  const { at } = useLocalSearchParams<{ at?: string }>();
  const { log } = useMealActions();
  const keep = useKeepFood();
  const isStill = useReducedMotion();

  const [plate, setPlate] = useState<MealLog>(() => {
    const draft = mealDraft.read(uid);
    return draft ? { ...draft, items: onceEach(draft.items) } : emptyMeal(uid, newId(), at ? new Date(Number(at)) : scenarioTime(new Date()));
  });
  // Two quick taps come before a render: each must see the other's food.
  const latest = useRef(plate);
  /** Foods that came from elsewhere than a tile: each has one of its own from then on, even once it is off the plate. */
  const [brought, setBrought] = useState<MealItem[]>(plate.items);
  /** The foods of the usual meals picked. */
  const [dinnerFoods, setDinnerFoods] = useState<MealItem[]>([]);
  /** The foods of the usual meal picked last, which go on one just after another. */
  const [dealt, setDealt] = useState<readonly string[]>([]);
  const [isLeaving, setIsLeaving] = useState(false);

  const isLogged = useRef(false);
  const change = (changed: (current: MealLog) => MealLog) => {
    // An estimate can still come in while the page sinks: it would be a draft of a meal that is logged.
    if (isLogged.current) return;
    const next = changed(latest.current);
    latest.current = next;
    setPlate(next);
    mealDraft.keep(next);
  };
  const setItems = (changed: (items: readonly MealItem[]) => readonly MealItem[]) => {
    setDealt([]);
    change((current) => ({ ...current, items: [...changed(current.items)] }));
  };

  const foods = useLive(sources.foods(uid));
  const recipes = useLive(sources.recipes(uid));
  const logged = useLive(sources.meals(uid));
  const plan = valueOf(useLive(sources.dietPlan(uid)));
  const meals = valueOf(logged);
  const library = valueOf(foods);
  const cookbook = valueOf(recipes);
  const name = mealName(plate.date);
  const day = plate.dayKey;

  const offered = useMemo(() => {
    const eaten = meals ?? [];
    const picks: Pick[] = [...(library ?? []).map((food) => ({ of: 'food', food }) as const), ...(cookbook ?? []).map((recipe) => ({ of: 'recipe', recipe }) as const)];
    const usualOf = usualAmounts(eaten);
    const byKey = new Map(picks.map((pick) => [pickKey(pick), pick]));
    const usual = usualFoods(eaten, name, day).flatMap((key) => byKey.get(key) ?? []).slice(0, mostUsualFoods);
    const recent = recentPicks(eaten, library ?? [], cookbook ?? []);
    return { picks, byKey, usualOf, dinners: usualMeals(eaten, name, day), usual, recent, lately: recent.filter((pick) => !usual.includes(pick)).slice(0, 8) };
  }, [meals, library, cookbook, name, day]);

  const asItem = (pick: Pick) => pickedItem(pick, offered.usualOf(pick), newId());
  /** Puts a food on the plate that no tile may be of. */
  const bring = (items: readonly MealItem[]) => {
    setBrought((known) => items.reduce<MealItem[]>(put, known));
    setItems((on) => items.reduce<readonly MealItem[]>(put, on));
  };
  const keepPicked = (pick: Pick) => pick.of === 'food' && keep(pick.food);

  const onDay = mealsInScope(plate, meals ?? [], 'day');
  const target = plan && planDayTarget(plan.days, day);

  const leave = () => {
    if (isLeaving) return;
    setIsLeaving(true);
    setTimeout(router.back, isStill ? 0 : sinks);
  };
  const isLogging = useRef(false);

  return {
    status: statusOf(foods, recipes, logged),
    plate, name, day, brought, dinnerFoods, dealt, isLeaving, leave, ...offered,
    onlyThis: totalsOf([plate]),
    /** What the day has with the plate, and without it. */
    eaten: totalsOf(onDay),
    base: totalsOf(onDay.filter((meal) => meal !== plate)),
    target: target?.calories ? target : undefined,
    mealsIn: (scope: Scope) => mealsInScope(plate, meals ?? [], scope),
    asItem,
    bring,
    /** A food as it is on the plate now, whatever has been drawn. */
    itemOf: (key: string) => onPlate(latest.current.items, key),
    /** On the plate, or off it again. */
    toggle(item: MealItem) {
      const key = foodKey(item);
      void Haptics.selectionAsync();
      setItems((items) => (onPlate(items, key) ? without(items, key) : [...items, { ...item, itemId: newId() }]));
    },
    togglePick(pick: Pick) {
      const item = asItem(pick);
      void Haptics.selectionAsync();
      if (onPlate(latest.current.items, foodKey(item))) return setItems((items) => without(items, foodKey(item)));
      keepPicked(pick);
      bring([item]);
    },
    /** On the plate if it isn't yet, to have its amount changed. */
    bringPick(pick: Pick, servings?: number) {
      keepPicked(pick);
      const item = servings ? pickedItem(pick, { value: servings }, newId()) : asItem(pick);
      if (servings || !onPlate(latest.current.items, foodKey(item))) bring([item]);
      return foodKey(item);
    },
    take(meal: UsualMeal) {
      void Haptics.selectionAsync();
      setDinnerFoods((known) => meal.items.reduce<MealItem[]>(put, known));
      change((current) => ({ ...current, items: taken(current.items, meal, offered.dinners, newId) }));
      setDealt(meal.items.map(foodKey));
    },
    setItem: (item: MealItem) => setItems((items) => put(items, item)),
    remove: (key: string) => setItems((items) => without(items, key)),
    /** Off the plate, and with no tile left behind: what an AI saw in a photo since taken again. */
    forget(keys: readonly string[]) {
      setBrought((known) => keys.reduce<MealItem[]>(without, known));
      setItems((items) => keys.reduce<readonly MealItem[]>(without, items));
    },
    moveTo: (date: Date) => change((current) => movedTo(current, date)),
    async submit() {
      if (isLogging.current || latest.current.items.length === 0) return;
      isLogging.current = true;
      // Said first, so the card is put up knowing it is to pour.
      justLogged.set(latest.current.mealId);
      isLogged.current = await log(latest.current);
      isLogging.current = false;
      if (!isLogged.current) return justLogged.set(undefined);
      mealDraft.clear(uid);
      leave();
    },
  };
}
export type Tray = ReturnType<typeof useTray>;
