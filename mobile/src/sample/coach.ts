import { addDays } from '@maths';

import { type Coach, type CoachContextKind, CoachRefused } from '@/data/coach';
import { paths } from '@/data/sources';
import type { DocumentStore } from '@/data/store';
import { dayKeyOf } from '@/day';
import { type CoachBlock, type CoachMessage, coachChat } from '@/models/social';

/** The sample build's coach (`in_memory_coach_repository.dart`): canned answers, written word by word and saved as the server saves them. */

const daily = 50;
const wordDelay = 30;
const wait = (milliseconds: number) => new Promise<void>((resolve) => setTimeout(resolve, milliseconds));

const tools: Partial<Record<CoachContextKind, string>> = {
  weight_trend: 'get_body_metrics', nutrition_day: 'get_nutrition', check_in: 'get_check_ins', expenditure: 'get_expenditure', exercise: 'get_exercise_progress',
};

const answers: Partial<Record<CoachContextKind, string>> = {
  weight_trend: 'Your trend weight is down **1.2 kg** over the last four weeks, about 0.3 kg a week, which is the rate you planned. Based on your 24 weigh-ins.',
  nutrition_day: "You've eaten 1,640 of your 2,200 kcal and **98 of your 160 g of protein** so far. A chicken breast and a yogurt would close most of the gap. Based on today's three meals.",
  check_in: "Your expenditure estimate rose by 90 kcal this week as your weight held steady on more food, so your target went up by the same. Based on this week's weigh-ins and meal logs.",
  expenditure: 'Your estimated expenditure is **2,480 kcal a day**, give or take 120. It comes from your weight trend and what you logged over the last 28 days.',
};
const answer = 'Over the last four weeks you trained **3.5 times a week** and your bench press estimated 1RM rose from 95 kg to 101 kg. Based on your 14 sessions.';

/** What it draws under an answer, on `today`. */
function blocksFor(kind: CoachContextKind, messageId: string, today: string): CoachBlock[] {
  const block = (name: string, kind: string, fallback: string, data: Record<string, unknown>, props: Record<string, unknown> = {}) => (index: number): CoachBlock => {
    const surfaceId = `${messageId}-${index}`;
    const bound = Object.fromEntries(Object.keys(data).map((key) => [key, { path: `/${key}` }]));
    return {
      surfaceId, kind, asOf: today, fallback,
      messages: [
        { version: 'v0.9', createSurface: { surfaceId, catalogId: 'compound.coach.v1' } },
        { version: 'v0.9', updateComponents: { surfaceId, components: [{ id: 'root', component: name, ...bound, ...props }] } },
        { version: 'v0.9', updateDataModel: { surfaceId, path: '/', value: data } },
      ],
    };
  };
  /** Readings on a straight line, with a little noise. */
  const line = (from: number, to: number, days: number, every: number, noise = 0) =>
    Array.from({ length: Math.floor(days / every) + 1 }, (_, index) => {
      const left = days - index * every;
      return { x: addDays(today, -left), y: Math.round((from + ((to - from) * (days - left)) / days + (noise * (((left * 7919) % 11) - 5)) / 5) * 100) / 100 };
    });
  const actions = (...actions: object[]) => block('Actions', 'actions', 'Shortcuts', { actions });
  const followUps = (...questions: string[]) => block('FollowUps', 'follow_ups', questions.join(' '), { questions });
  const drawn = (() => {
    switch (kind) {
      case 'weight_trend':
        return [
          block('TrendChart', 'trend_chart', 'Weight trend over eight weeks: 73.1 to 72.3 kg.', { points: line(73.1, 72.3, 56, 2, 0.4), trend: line(73.1, 72.3, 56, 7), unit: 'kg' }, { metric: 'weight' }),
          actions({ kind: 'log_weight' }, { kind: 'open_metric', metric: 'weight' }),
          followUps('How much should I eat to lose faster?', 'Is my protein high enough?'),
        ];
      case 'nutrition_day': {
        const rows = [['calories', 1640, 2200, 'kcal'], ['protein', 98, 160, 'g'], ['carbs', 180, 240, 'g'], ['fat', 52, 70, 'g']];
        return [
          block('TargetBars', 'target_bars', 'Food so far: 1,640 of 2,200 kcal, 98 of 160 g protein, 180 of 240 g carbs, 52 of 70 g fat.', {
            day: today, rows: rows.map(([nutrient, value, target, unit]) => ({ nutrient, value, target, unit })),
          }),
          actions({ kind: 'log_meal' }),
        ];
      }
      case 'check_in':
        return [
          block('StatRow', 'stat_row', 'Expenditure 2,480 kcal, calorie target 2,200 kcal, weekly change -0.3 kg.', {
            stats: [{ key: 'expenditure', value: 2480, unit: 'kcal' }, { key: 'calorie_target', value: 2200, unit: 'kcal' }, { key: 'weight_rate_per_week', value: -0.3, unit: 'kg_per_week' }],
          }),
          actions({ kind: 'open_check_in' }, { kind: 'open_diet_plan' }),
        ];
      case 'expenditure':
        return [block('TrendChart', 'trend_chart', 'Expenditure over four weeks: 2,390 to 2,480 kcal.', { points: line(2390, 2480, 28, 1, 15), unit: 'kcal' }, { metric: 'expenditure' })];
      default:
        return [
          block('StatRow', 'stat_row', 'Bench press estimated 1RM 101 kg, average steps 8,200.', {
            stats: [{ key: 'exercise_e1rm:system-barbell-bench-press', value: 101, unit: 'kg', exerciseName: 'Bench Press' }, { key: 'steps_average', value: 8200, unit: 'steps' }],
          }),
          followUps('What should I train next?'),
        ];
    }
  })();
  return drawn.map((make, index) => make(index));
}

export function sampleCoach(store: DocumentStore, uid: string): Coach {
  let sent = 0;
  return {
    async *ask({ chatId, message, context: { kind }, isAgain }) {
      const settings = await store.readFromServer(paths.privateSettings(uid));
      if (settings?.coach_consent !== true) throw new CoachRefused('consent');
      if (chatId < addDays(dayKeyOf(new Date()), -1)) throw new CoachRefused('pastDay');
      if (sent === daily) throw new CoachRefused('dailyLimit');
      sent += 1;
      yield { type: 'reading', tool: tools[kind] ?? 'get_workout_history' };
      await wait(wordDelay * 20);
      const text = answers[kind] ?? answer;
      for (const word of text.split(' ')) {
        await wait(wordDelay);
        yield { type: 'text', text: `${word} ` };
      }
      const now = new Date();
      const messageId = `${chatId}-${now.getTime()}`;
      const blocks = blocksFor(kind, messageId, dayKeyOf(now));
      for (const block of blocks) {
        yield { type: 'reading', tool: 'show_block' };
        await wait(wordDelay * 10);
        yield { type: 'block', block };
      }
      const path = `${paths.coachChats(uid)}/${chatId}`;
      const stored = await store.readFromServer(path);
      const chat = stored ? coachChat.decode(stored) : { id: chatId, day: chatId, title: message, createdAt: now, updatedAt: now, contextKind: kind, messages: [] };
      const isLast = isAgain && chat.messages.at(-2)?.text === message;
      const messages: CoachMessage[] = [
        ...(isLast ? chat.messages.slice(0, -2) : chat.messages),
        { id: `${messageId}-q`, role: 'user', text: message, createdAt: now },
        { id: messageId, role: 'assistant', text, createdAt: now, blocks },
      ];
      await store.merge(path, coachChat.encode({ ...chat, updatedAt: now, messages }));
      yield { type: 'finished', messageId, text, remaining: daily - sent, blocks };
    },
  };
}

/** Yesterday's chat, saved before today's begins. */
export function sampleChat(now: Date) {
  const day = addDays(dayKeyOf(now), -1);
  const at = new Date(now.getTime() - 24 * 3600 * 1000);
  const messages: CoachMessage[] = [
    { id: 'sample-question', role: 'user', text: 'Am I losing at the rate I planned?', createdAt: at },
    { id: 'sample-answer', role: 'assistant', text: answers.weight_trend!, createdAt: at, blocks: blocksFor('weight_trend', 'sample-answer', day) },
  ];
  return { id: day, day, title: 'Am I losing at the rate I planned?', createdAt: at, updatedAt: at, contextKind: 'weight_trend', messages };
}
