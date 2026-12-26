import type { Exercise, WorkoutSet } from '@/features/workout/model';

/** Sample data for the look review: no account, no Firebase, nothing saved. */

type Row = [weightKg: number, reps: number, last?: [number, number, number?]];

const sets = (id: string, warmups: Row[], working: Row[]): WorkoutSet[] =>
  [...warmups.map((row) => ({ row, isWarmup: true })), ...working.map((row) => ({ row, isWarmup: false }))].map(
    ({ row: [weightKg, reps, last], isWarmup }, index) => ({
      id: `${id}-${index + 1}`,
      isWarmup,
      weightKg,
      reps,
      last: last ? { weightKg: last[0], reps: last[1], rir: last[2] } : undefined,
    }),
  );

export const pullDay: { name: string; subtitle: string; exercises: Exercise[] } = {
  name: 'Pull Day A',
  subtitle: 'Week 3 of 6 · ~55 min',
  exercises: [
    {
      id: 't-bar-row',
      name: 'T-Bar Row',
      image: require('@assets/exercises/TBarRow.webp'),
      restSeconds: 150,
      progressionNote: '+2.5 kg today. You hit 10 reps on every working set last time.',
      sets: sets('t-bar-row', [[30, 10]], [[62.5, 8, [60, 10, 1]], [62.5, 8, [60, 10, 1]], [62.5, 8, [60, 10, 0]]]),
    },
    {
      id: 'lat-pulldown',
      name: 'Wide Grip Cable Lat Pulldown',
      image: require('@assets/exercises/WideGripCableLatPulldown.webp'),
      restSeconds: 120,
      sets: sets('lat-pulldown', [], [[65, 11, [65, 10, 2]], [65, 11, [65, 10, 1]], [65, 11, [65, 9, 0]]]),
    },
    {
      id: 'seated-row',
      name: 'Seated Row',
      image: require('@assets/exercises/SeatedRow.webp'),
      restSeconds: 120,
      sets: sets('seated-row', [], [[70, 10, [70, 9, 2]], [70, 10, [70, 9, 1]], [70, 10, [70, 9, 1]]]),
    },
    {
      id: 'preacher-curl',
      name: 'EZ Barbell Preacher Curl',
      image: require('@assets/exercises/EZBarbell_PreacherCurl.webp'),
      restSeconds: 90,
      sets: sets('preacher-curl', [], [[27.5, 12, [27.5, 11, 1]], [27.5, 12, [27.5, 11, 1]], [27.5, 12, [27.5, 10, 0]]]),
    },
    {
      id: 'hammer-curl',
      name: 'Cable Rope Hammer Curl',
      image: require('@assets/exercises/CableRopeHammerCurl.webp'),
      restSeconds: 90,
      sets: sets('hammer-curl', [], [[22.5, 12, [20, 14, 2]], [22.5, 12, [20, 13, 1]]]),
    },
  ],
};

/** The tracker runs on this one workout until it is ported, so only its plan can be started. */
export const canTrack = (workoutId: string) => workoutId === 'sample-pull';
