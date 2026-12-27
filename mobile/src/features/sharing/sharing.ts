/** Sending a workout or a mesocycle to friends, and keeping one that was sent (`share_to_follower_cubit.dart`, `shared_item_cubit.dart`, `copySharedItem`). */
import type { Change } from '@/data/changes';
import { paths } from '@/data/sources';
import { fullName, profilePicture } from '@/features/social/profile';
import { type Share, activityNotification, share as shareModel } from '@/models/social';
import { type Exercise, type Mesocycle, type WorkoutTemplate, exercise as exerciseModel, mesocycle as mesocycleModel, workoutTemplate } from '@/models/training';
import type { User } from '@/models/user';

export type SharedPlan = { kind: 'template'; payload: WorkoutTemplate } | { kind: 'mesocycle'; payload: Mesocycle };

/** A share and a notification for each friend. */
export function sending(plan: SharedPlan, recipientIds: readonly string[], { me, now, newId }: { me: User; now: Date; newId: () => string }): Change[] {
  return recipientIds.flatMap((recipientId) => {
    const id = newId();
    return [
      { path: paths.share(id), stored: shareModel.encode({ id, fromUserId: me.userId, toUserId: recipientId, dateCreated: now, status: 'pending', ...plan }) },
      {
        path: `${paths.notifications(recipientId)}/share_${id}`,
        stored: activityNotification.encode({
          type: 'share', actorId: me.userId, actorName: fullName(me) ?? 'Someone', actorImageUrl: profilePicture(me), sessionId: '', sessionAuthorId: recipientId,
          commentText: plan.payload.name, dateCreated: now, isRead: false, isReply: false, shareId: id,
        }),
      },
    ];
  });
}

/** The days in it: a workout is its own. */
export const daysIn = ({ kind, payload }: SharedPlan): readonly WorkoutTemplate[] => (kind === 'mesocycle' ? payload.workoutTemplates : [payload]);

const answered = ({ id }: Share, status: 'accepted' | 'dismissed'): Change => ({ path: paths.share(id), stored: { [shareModel.keys.status]: status }, isUpdate: true });

export const declining = (share: Share): Change => answered(share, 'dismissed');

/**
 * Keeps a copy with new ids throughout. The sender's own exercises are copied too, and everything that
 * names one points at the copy; without that the workout would hold exercises the user doesn't have.
 */
export function accepting(share: Share, library: readonly Exercise[], { uid, now, newId }: { uid: string; now: Date; newId: () => string }): Change[] {
  const own = { authorId: uid, dateCreated: now, dateModified: now };
  const known = new Set(library.map(({ id }) => id));
  const copies = new Map<string, Exercise>();
  daysIn(share).forEach(({ exercises }) =>
    exercises.forEach(({ exercise }) => {
      if (!exercise.isSystemExercise && !known.has(exercise.id) && !copies.has(exercise.id)) copies.set(exercise.id, { ...exercise, ...own, id: newId() });
    }),
  );
  const copyDay = (day: WorkoutTemplate): WorkoutTemplate => ({
    ...day, ...own, workoutId: newId(),
    // The sender's gym means nothing here.
    gymProfileId: undefined,
    exercises: day.exercises.map((planned) => ({
      ...planned, id: newId(), exercise: copies.get(planned.exercise.id) ?? planned.exercise,
      substituteExerciseIds: planned.substituteExerciseIds.map((id) => copies.get(id)?.id ?? id),
    })),
  });
  const kept: Change =
    share.kind === 'mesocycle'
      ? mesocycleChange(uid, { ...share.payload, ...own, id: newId(), workoutTemplates: share.payload.workoutTemplates.map(copyDay) })
      : workoutChange(uid, copyDay(share.payload));
  return [...[...copies.values()].map((exercise) => ({ path: `${paths.exercises}/${exercise.id}`, stored: exerciseModel.encode(exercise) })), kept, answered(share, 'accepted')];
}

const mesocycleChange = (uid: string, copy: Mesocycle): Change => ({ path: `${paths.mesocycles(uid)}/${copy.id}`, stored: mesocycleModel.encode(copy) });
const workoutChange = (uid: string, copy: WorkoutTemplate): Change => ({ path: `${paths.workouts(uid)}/${copy.workoutId}`, stored: workoutTemplate.encode(copy) });
