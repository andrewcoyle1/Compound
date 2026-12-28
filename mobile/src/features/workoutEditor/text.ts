/** The workout editor's words (`editor_text.dart`). */
import { intraSetRest } from '@/features/settings/rules';
import * as format from '@/format';
import { type MessageKey, formatNumber, t } from '@/l10n';
import type { SetTarget, WorkoutSettings, WorkoutTemplateExercise } from '@/models/training';

import { type SetKind, dropStep, kindOf, weekSegments } from './editor';

const kindNames = {
  standard: 'editorKindStandard', amrap: 'editorKindFailure', myo: 'editorKindMyo', restPause: 'editorKindRestPause', cluster: 'editorKindCluster', drop: 'editorKindDrop',
  partials: 'editorKindPartials', stretch: 'editorKindStretch', hold: 'editorKindHold',
} as const satisfies Record<SetKind, MessageKey>;
export const kindName = (kind: SetKind): string => t(kindNames[kind]);

/** What marks a set that isn't a standard one: "Drop set", "Failure 8+". */
export function kindChip(target: SetTarget): string | undefined {
  const kind = kindOf(target);
  if (kind === 'standard') return undefined;
  return kind === 'amrap' && target.amrapTargetReps !== undefined ? t('editorFailureChip', { reps: target.amrapTargetReps }) : kindName(kind);
}

/** "−20%" */
export const dropStepText = (percent: number) => `−${format.percent(percent / 100)}`;

function repsOf({ minReps, maxReps }: SetTarget): string | undefined {
  const [low, high] = [minReps ?? maxReps, maxReps ?? minReps];
  if (low === undefined || high === undefined) return undefined;
  if (low === high) return t('repCount', { count: low });
  return t('editorRepRange', { range: `${formatNumber(Math.min(low, high))}–${formatNumber(Math.max(low, high))}` });
}

/** What the set asks for past its reps: "8 reps, then −20% ×2 to failure", "3 mini-sets, 15 s breath". */
export function setSummary(target: SetTarget, settings: WorkoutSettings): string | undefined {
  const reps = repsOf(target);
  const then = (piece: string) => (reps ? t('editorThen', { first: reps, second: piece }) : piece);
  const kind = kindOf(target);
  switch (kind) {
    case 'standard':
      return undefined;
    case 'amrap':
      return target.amrapTargetReps === undefined ? t('editorAmrap') : t('editorAmrapTarget', { reps: target.amrapTargetReps });
    case 'drop': {
      if (!target.dropCount) return reps;
      const steps = `${dropStepText(dropStep(target))} ×${formatNumber(target.dropCount)}`;
      return then(target.dropReps === undefined ? `${steps} ${t('editorToFailure')}` : `${steps}, ${t('editorEach', { reps: t('repCount', { count: target.dropReps }) })}`);
    }
    case 'myo':
    case 'restPause':
    case 'cluster':
      if (!target.miniSetCount) return reps;
      return t('editorBreath', { miniSets: t('editorMiniSets', { count: target.miniSetCount }), rest: t('editorSeconds', { seconds: intraSetRest(kind, settings) }) });
    case 'partials':
      return then(target.partialReps === undefined ? t('editorPartialsToFailure') : t('editorPartials', { count: target.partialReps }));
    case 'stretch':
    case 'hold':
      return target.holdSeconds === undefined ? reps : then(t(kind === 'hold' ? 'editorHold' : 'editorStretch', { seconds: target.holdSeconds }));
  }
}

/** "Week 3", "Weeks 2–8", or "From week 9", which runs on. */
export function weeksText(from: number, through?: number): string {
  if (through === undefined) return t('editorFromWeek', { week: from });
  return through <= from ? t('editorWeek', { week: from }) : t('editorWeeks', { from, through });
}

/** "Week 1: 2 sets · From week 2: 3 sets" */
export function weeksSummary(exercise: WorkoutTemplateExercise): string {
  const segments = weekSegments(exercise);
  if (segments.length === 0) return t('editorSameEveryWeek');
  return segments.map(({ from, through, sets }) => t('editorSegment', { weeks: weeksText(from, through), sets: t('setCount', { count: sets }) })).join(' · ');
}

/** "6+": past six is not told apart. */
export const rirText = (rir: number) => (rir >= 6 ? `${formatNumber(6)}+` : formatNumber(rir));

export const automatic = (value: string | undefined) => value ?? t('editorAutomatic');

/** What the plan sets: "3 warm-ups · 2:00 rest · 2 alternatives · notes · link · varies by week". */
export function planSummary({ warmupSetCount, restSeconds, substituteExerciseIds, notes, linkUrl, setTargetsByMicrocycle }: WorkoutTemplateExercise): string | undefined {
  const parts = [
    warmupSetCount !== undefined && t('warmupCount', { count: warmupSetCount }),
    restSeconds && t('editorRestPart', { time: format.duration(restSeconds) }),
    substituteExerciseIds.length > 0 && t('editorAlternatives', { count: substituteExerciseIds.length }),
    notes?.trim() && t('editorNotesPart'),
    linkUrl?.trim() && t('editorLinkPart'),
    setTargetsByMicrocycle.length > 0 && t('editorVariesByWeek'),
  ];
  return parts.filter(Boolean).join(' · ') || undefined;
}
