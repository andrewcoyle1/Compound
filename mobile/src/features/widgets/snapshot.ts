/** What the Home Screen widgets show (`widget_snapshot.dart`), as `WidgetSnapshot.swift` reads it. */
import { dayKeyOf, startOfDay } from '@/day';
import { type MesocycleRun, isRest, scheduledToday } from '@/features/programs/schedule';
import { streakSettings } from '@/features/workout/finish';
import type { WorkoutSession } from '@/models/training';
import type { User } from '@/models/user';

/** Swift counts a date's seconds from the start of 2001. */
const swiftDate = (date: Date) => date.getTime() / 1000 - 978307200;

export function widgetSnapshot({ profile, run, sessions, now, firstWeekday }: { profile: User; run: MesocycleRun | undefined; sessions: readonly WorkoutSession[]; now: Date; firstWeekday: number }) {
  const workoutOn = (date: Date) => {
    const day = run && scheduledToday(run, sessions, date);
    return day && { name: day.dayPlan.name, exerciseCount: day.dayPlan.exercises.length, isRestDay: isRest(day.dayPlan), isCompleted: day.completedSessionId !== undefined };
  };
  const { weekStreak, weekSessions, weekGoal } = streakSettings(sessions, { profile, now, firstWeekday });
  const today = startOfDay(dayKeyOf(now));
  return {
    todaysWorkout: workoutOn(now),
    // For any later day: the schedule only moves when a workout is logged, and the app then writes again.
    upcomingWorkout: workoutOn(new Date(today.getFullYear(), today.getMonth(), today.getDate() + 1)),
    day: swiftDate(today),
    currentStreak: weekStreak,
    sessionsThisWeek: weekSessions,
    weeklyGoal: weekGoal,
    updatedAt: swiftDate(now),
  };
}
