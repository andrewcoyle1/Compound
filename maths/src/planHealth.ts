import type { PlanSession, PlanSport, PlanWeek } from './trainingPlan.ts';

/**
 * What a sore spot, an illness or days off change in one week of a plan. It only ever takes training away: a changed
 * week has no more minutes and no more hard work than the planned one. It is no diagnosis, and it says when to have
 * something looked at. `docs/specs/training-plan.md` has the sources and Compound's own choices.
 */
export type SoreArea = 'foot' | 'ankle' | 'shin' | 'calf' | 'knee' | 'thigh' | 'hip' | 'back' | 'shoulder';

export interface SoreSpot {
  area: SoreArea;
  /** The worst it gets while training or after, from 0 to 10. */
  pain: number;
  /** It is worse the morning after training, or worse than a week ago. */
  isWorse: boolean;
}

/** A head cold is a runny nose, sneezing or a sore throat and nothing else. Anything in the chest or stomach, aches or a fever is the other. */
export type Illness = 'headCold' | 'feverOrChest';

export interface PlanHealth {
  sore?: readonly SoreSpot[];
  illness?: Illness;
  /** Days in a row with no training, just before this week. */
  daysOff?: number;
}

export type HealthNote =
  /** Hard work and part of the long session were taken out of a sport. */
  | 'eased'
  /** A sport was stopped for the week. */
  | 'stopped'
  /** A stopped sport's sessions are done as easy rides or swims. */
  | 'swapped'
  /** Pain above the limit, or getting worse: have it looked at. */
  | 'getItChecked'
  /** Pain in the shin or foot when running can be the bone: have it looked at before running again. */
  | 'boneCheck'
  | 'headCold'
  | 'noTraining'
  | 'comingBack'
  /** Too long off for this week to be eased: write the plan again from today. */
  | 'planAgain'
  /** There is a race this week and the week was changed. */
  | 'raceInDoubt';

export interface AdjustedWeek {
  week: PlanWeek;
  notes: HealthNote[];
}

/** Everything here is Compound's own choice, except where a comment names a source. */
export const PLAN_HEALTH = {
  /** The sports that load each area. */
  loads: {
    foot: ['run'],
    ankle: ['run'],
    shin: ['run'],
    calf: ['run'],
    knee: ['run', 'ride'],
    thigh: ['run', 'ride'],
    hip: ['run', 'ride'],
    back: ['run', 'ride'],
    shoulder: ['swim'],
  } as Readonly<Record<SoreArea, readonly PlanSport[]>>,
  /** Where running pain can be a bone stress injury, which is not trained through (Warden 2014). */
  bone: ['foot', 'shin'] as readonly SoreArea[],
  /**
   * Up to `fine` a sport goes on as planned. Up to `most` it goes on eased, as long as the pain is no worse the next
   * morning or week to week: the pain-monitoring model of Silbernagel 2007, which let runners with a sore Achilles
   * tendon keep running. Above it, the sport stops.
   */
  pain: { fine: 2, most: 5 },
  /** An eased long session keeps this share. */
  easedLong: 0.75,
  /** What takes a stopped sport's place, first choice first. Nothing takes a swim's. */
  instead: { run: ['ride', 'swim'], ride: ['swim'], swim: [] } as Readonly<Record<PlanSport, readonly PlanSport[]>>,
  /** The longest session that stands in for another. A long run is not made up for in the pool. */
  insteadMost: { ride: 90, swim: 60, run: 0 },
  /** With a head cold: easy only, and no session longer than the 40 minutes of Weidner 1998. */
  headColdMost: 40,
  /** After days off: the share of each session that is kept, and whether hard work comes back yet. Past the last row, plan again. */
  daysOff: [
    { upTo: 2, share: 1, hard: true },
    { upTo: 6, share: 0.85, hard: false },
    { upTo: 13, share: 0.7, hard: false },
    { upTo: 27, share: 0.5, hard: false },
  ],
  shortest: 20,
} as const;

type Level = 'asPlanned' | 'eased' | 'stopped';

const five = (minutes: number) => Math.round(minutes / 5) * 5;
const stops = (spot: SoreSpot) => spot.pain > PLAN_HEALTH.pain.most || spot.isWorse;

/** What the sore spots do to each sport. One that only eases never undoes another that stops. */
function soreLevels(sore: readonly SoreSpot[]): Record<PlanSport, Level> {
  const H = PLAN_HEALTH;
  const level: Record<PlanSport, Level> = { swim: 'asPlanned', ride: 'asPlanned', run: 'asPlanned' };
  for (const spot of sore) {
    if (spot.pain <= H.pain.fine) continue;
    for (const sport of H.loads[spot.area]) {
      const to: Level = stops(spot) || (sport === 'run' && H.bone.includes(spot.area)) ? 'stopped' : 'eased';
      if (to === 'stopped' || level[sport] === 'asPlanned') level[sport] = to;
    }
  }
  return level;
}

/** The sports that sore spots stop for the week. */
export function stoppedSports(sore: readonly SoreSpot[]): PlanSport[] {
  const level = soreLevels(sore);
  return (['swim', 'ride', 'run'] as const).filter((sport) => level[sport] === 'stopped');
}

/** One week of a plan, changed for how someone is. Pass the changed week on to `weekWorkouts` in place of the planned one. */
export function adjustWeek(week: PlanWeek, health: PlanHealth): AdjustedWeek {
  const H = PLAN_HEALTH;
  const notes = new Set<HealthNote>();
  const done = (sessions: PlanSession[]): AdjustedWeek => {
    const changed = sessions.length !== week.sessions.length || sessions.some((s, i) => s !== week.sessions[i]);
    // A lift made lighter for a sore spot is a change too.
    if (changed && notes.size === 0) notes.add('eased');
    if (changed && week.races.length > 0) notes.add('raceInDoubt');
    const minutes = sessions.reduce((sum, s) => sum + (s.kind === 'lift' ? 0 : s.minutes), 0);
    return { week: changed ? { ...week, sessions, minutes } : week, notes: [...notes] };
  };

  if (health.illness === 'feverOrChest') {
    notes.add('noTraining');
    return done([]);
  }

  const sore = (health.sore ?? []).filter((spot) => spot.pain > H.pain.fine);
  for (const spot of sore) {
    if (stops(spot)) notes.add('getItChecked');
    if (H.bone.includes(spot.area)) notes.add('boneCheck');
  }
  const level = soreLevels(sore);

  const off = health.daysOff ?? 0;
  const back = H.daysOff.find((row) => off <= row.upTo);
  if (!back) {
    notes.add('planAgain');
    return done([]);
  }
  if (back.share < 1) notes.add('comingBack');
  const hasCold = health.illness === 'headCold';
  if (hasCold) notes.add('headCold');
  const isGentle = hasCold || !back.hard;

  const sessions: PlanSession[] = [];
  for (const planned of week.sessions) {
    if (planned.kind === 'lift') {
      sessions.push(planned.effort === 'full' && (isGentle || sore.length > 0) ? { ...planned, effort: 'light' } : planned);
      continue;
    }
    let session = planned;
    const how = level[planned.kind];
    if (how === 'stopped') {
      notes.add('stopped');
      const instead = H.instead[planned.kind].find((sport) => level[sport] !== 'stopped');
      // A run off the bike has no ride or swim that stands for it.
      if (!instead || planned.isBrick) continue;
      notes.add('swapped');
      session = { ...planned, kind: instead, effort: 'easy', isLong: false, minutes: Math.min(planned.minutes, H.insteadMost[instead]) };
    } else if (how === 'eased') {
      if (planned.isBrick) continue;
      if (planned.effort === 'hard' || planned.isLong) {
        notes.add('eased');
        session = { ...planned, effort: 'easy', minutes: planned.isLong ? five(planned.minutes * H.easedLong) : planned.minutes };
      }
    }
    if (isGentle && session.effort === 'hard') session = { ...session, effort: 'easy' };
    const most = Math.min(session.minutes, hasCold ? H.headColdMost : Infinity, Math.max(H.shortest, five(session.minutes * back.share)));
    if (most !== session.minutes) session = { ...session, minutes: most };
    sessions.push(session);
  }
  return done(sessions);
}
