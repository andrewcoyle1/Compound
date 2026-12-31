import { getLocales } from 'expo-localization';

import type { FlutterArguments } from './arguments';
import flutterEn from './flutter.en.json';
import flutterEs from './flutter.es.json';
import { type Argument, formatMessage } from './message';
import ownEn from './own.en.json';
import ownEs from './own.es.json';

/** The arguments of the messages in `own.*.json`, as `arguments.ts` holds the Flutter app's. */
type OwnArguments = {
  trayMealTitle: { first: string; second: string };
  trayTimes: { count: number };
  trayMore: { name: string };
  trayLess: { name: string };
  trayChangeAmount: { name: string };
  trayLog: { calories: string };
  trayLogCalories: { calories: string };
  trayUsual: { amount: string };
  trayEstimate: { words: string };
  trayPhotoFound: { count: number };
  nutritionLastWeekMeal: { meal: string; weekday: string };
  nutritionLogNamed: { name: string };
  nutritionMoreFoods: { count: number };
  nutritionMacroInitials: { protein: string; carbs: string; fat: string };
  todayMomentMeals: { count: number };
  todayPlannedAt: { time: string };
  todayKcalInMeals: { count: number };
  todayMealNext: { meal: string };
  todayWeighedMorning: { unit: string };
  todayWeighedToday: { unit: string };
  todayWeighedLast: { unit: string };
  todayOpensAt: { exercise: string; figures: string };
  todayWeekOf: { week: number; weeks: number };
  todayYourBest: { exercise: string; record: string };
  todayStepsToGo: { steps: string };
  todayWorkoutsOfGoal: { sessions: number; goal: number };
  todayWeekStreak: { weeks: number };
  unitGrams: { value: string };
  unitKilogramsShort: { value: string };
  unitKcal: { value: string };
  unitPoundsShort: { value: string };
  unitKilometersShort: { value: string };
  unitMilesShort: { value: string };
  unitTonnesShort: { value: string };
  todayProteinGap: { amount: string };
  checkInTrendDownBy: { amount: string };
  checkInTrendUpBy: { amount: string };
  calorieProgress: { eaten: string; target: string };
  weeklyReviewSessionsLeft: { count: number };
  trackerRirValue: { value: string };
  trackerSetCompleted: { name: string };
  trackerCompleteSet: { name: string };
  programMicrocycleMeaning: { count: number };
  trackerSetsLeft: { count: number };
  trackerStripCurrent: { progress: string };
  trackerResumeNamed: { name: string };
  macroLeft: { value: string };
  caloriesConsumed: { value: string };
  unitMilliliters: { value: string };
  unfollowTitle: { name: string };
  unitPieces: { value: string; count: number };
};

type Arguments = FlutterArguments & OwnArguments;
export type MessageKey = keyof typeof flutterEn | keyof typeof ownEn;
type Rest<Key extends MessageKey> = Key extends keyof Arguments ? [args: Arguments[Key]] : [];
export type Translate = <Key extends MessageKey>(key: Key, ...rest: Rest<Key>) => string;

export const catalogs: Record<'en' | 'es', Record<MessageKey, string>> = {
  en: { ...flutterEn, ...ownEn },
  es: { ...flutterEs, ...ownEs },
};

export function translator(language: keyof typeof catalogs): Translate {
  const messages = catalogs[language];
  return (key, ...rest) => formatMessage(messages[key], rest[0] as Record<string, Argument> | undefined);
}

const device = getLocales()[0];

/** The app's language: Spanish when it is the device's, else English. iOS restarts the app when it changes. */
export const language: keyof typeof catalogs = device?.languageCode === 'es' ? 'es' : 'en';

/** For formatting numbers and dates: the device's own locale when the app speaks its language. */
export const locale: string = device?.languageCode === language ? device.languageTag : 'en-US';

/** `t('streakWeeks', { weeks: 3 })` is "3 weeks". */
export const t = translator(language);

/** `value` with the locale's separators and at most `digits` decimals. */
export const formatNumber = (value: number, digits = 0) => value.toLocaleString(locale, { maximumFractionDigits: digits });
