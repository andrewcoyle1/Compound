/** Sending a workout or a mesocycle to friends, and keeping one that was sent (`share_to_follower_cubit.dart`, `shared_item_cubit.dart`, `copySharedItem`). */
import type { Change } from '@/data/changes';
import { paths } from '@/data/sources';
import { copiedDays, savingExercise } from '@/features/library/copies';
import { fullName, profilePicture } from '@/features/social/profile';
import { type Share, activityNotification, share as shareModel } from '@/models/social';
import { type Exercise, type Mesocycle, type WorkoutTemplate, mesocycle as mesocycleModel, workoutTemplate } from '@/models/training';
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

/** Keeps a copy, with the sender's own exercises. */
export function accepting(share: Share, library: readonly Exercise[], made: { uid: string; now: Date; newId: () => string }): Change[] {
  const { uid, now, newId } = made;
  const { days, exercises } = copiedDays(daysIn(share), library, made);
  const kept: Change[] =
    share.kind === 'mesocycle'
      ? [mesocycleChange(uid, { ...share.payload, authorId: uid, dateCreated: now, dateModified: now, id: newId(), workoutTemplates: days })]
      : days.map((copy) => ({ path: `${paths.workouts(uid)}/${copy.workoutId}`, stored: workoutTemplate.encode(copy) }));
  return [...exercises.map(savingExercise), ...kept, answered(share, 'accepted')];
}

const mesocycleChange = (uid: string, copy: Mesocycle): Change => ({ path: `${paths.mesocycles(uid)}/${copy.id}`, stored: mesocycleModel.encode(copy) });
