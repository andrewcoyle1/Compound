import { createContext, use } from 'react';

import type { SheetClose } from '@/navigation';

/** Closes the sheet a screen is in, and does `then` once it is gone; where it isn't in one, only `then`. */
export const LeaveSheet = createContext<SheetClose>((then) => then?.());
export const useLeaveSheet = () => use(LeaveSheet);
