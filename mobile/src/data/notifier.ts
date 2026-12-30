import type { Reminder, ReminderKind } from '@/features/notifications/reminders';

/** Whether the system lets the app notify. `unasked` shows its prompt when asked, once; `denied` only Settings can change. */
export type Permission = 'unasked' | 'denied' | 'allowed';

/** The notifications this device shows. */
export interface Notifier {
  permission(): Promise<Permission>;
  /** Asks with the system's prompt, if it never has. */
  ask(): Promise<Permission>;
  /** Sets one, in place of any of its kind. */
  set(reminder: Reminder): Promise<void>;
  withdraw(kind: ReminderKind): Promise<void>;
  /** Takes the pushes already delivered out of Notification Center. */
  clearPushes(): Promise<void>;
}

/** Where pushes to this device go. */
export interface PushAddress {
  /** Tells of the token now, and of each that replaces it. */
  watch(onToken: (token: string) => void, onError: (error: unknown) => void): () => void;
  /** Retires it, so the next account signed in here doesn't get the last one's pushes. */
  retire(): Promise<void>;
}

/** Shows nothing, for samples and tests. */
export function memoryNotifier(permission: Permission = 'allowed') {
  let current = permission;
  const pending = new Map<ReminderKind, Reminder>();
  return {
    pending,
    permission: async () => current,
    ask: async () => (current = current === 'unasked' ? 'allowed' : current),
    set: async (reminder: Reminder) => void pending.set(reminder.kind, reminder),
    withdraw: async (kind: ReminderKind) => void pending.delete(kind),
    clearPushes: async () => undefined,
  } satisfies Notifier & { pending: Map<ReminderKind, Reminder> };
}

export const noPushAddress: PushAddress = { watch: () => () => undefined, retire: async () => undefined };
