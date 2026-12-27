import { createContext, use } from 'react';

import type { SheetClose } from '@/navigation';

/** Closes the sheet the coach is in, and does `then` once it is gone; where the coach isn't in one, only `then`. */
export const LeaveCoach = createContext<SheetClose>((then) => then?.());
export const useLeaveCoach = () => use(LeaveCoach);
