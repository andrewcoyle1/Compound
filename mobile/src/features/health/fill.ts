import { useState } from 'react';

import type { Health } from '@/data/health';
import { reportError } from '@/data/store';
import { useSession } from '@/features/auth/SessionProvider';
import type { User } from '@/models/user';

export type Fillable = 'sex' | 'birth' | 'height' | 'weight';
type Filled = Pick<User, 'submittedGender' | 'submittedDateOfBirth' | 'submittedHeightCentimeters' | 'submittedWeightKilograms'>;

const oldest = 120;
/** What the wheels show (`HeightWheels`). */
const heights = { min: 100, max: 250 };
const within = (value: number | undefined, { min, max }: { min: number; max: number }) => (value !== undefined && Math.round(value) >= min && Math.round(value) <= max ? Math.round(value) : undefined);

/** Asks for the one thing a question is about, and reads it. A figure its control can't show counts as nothing found. */
export async function readFill(health: Health, question: Fillable, { now, weights }: { now: Date; weights: { min: number; max: number } }): Promise<Partial<Filled> | undefined> {
  if (!health.isAvailable()) return undefined;
  switch (question) {
    case 'sex': {
      await health.ask('sex');
      const submittedGender = await health.sex();
      return submittedGender && { submittedGender };
    }
    case 'birth': {
      await health.ask('dateOfBirth');
      const submittedDateOfBirth = await health.dateOfBirth();
      const earliest = new Date(now.getFullYear() - oldest, now.getMonth(), now.getDate());
      return submittedDateOfBirth && submittedDateOfBirth >= earliest && submittedDateOfBirth <= now ? { submittedDateOfBirth } : undefined;
    }
    case 'height': {
      await health.ask('height');
      const submittedHeightCentimeters = within(await health.heightCentimeters(), heights);
      return submittedHeightCentimeters === undefined ? undefined : { submittedHeightCentimeters };
    }
    case 'weight': {
      await health.ask('weight');
      const submittedWeightKilograms = within(await health.weightKilograms(), weights);
      return submittedWeightKilograms === undefined ? undefined : { submittedWeightKilograms };
    }
  }
}

export type FillState = 'idle' | 'reading' | 'filled' | 'notFound';

/** "Fill from Apple Health" on a question. */
export function useFill(question: Fillable, weights: { min: number; max: number }, onFill: (found: Partial<Filled>) => void) {
  const { health } = useSession();
  const [state, setState] = useState<FillState>('idle');
  const fill = async () => {
    setState('reading');
    const found = await readFill(health, question, { now: new Date(), weights }).catch((error: unknown) => {
      reportError('Could not read Apple Health', error);
      return undefined;
    });
    if (found) onFill(found);
    setState(found ? 'filled' : 'notFound');
  };
  return { state, fill, isAvailable: health.isAvailable() };
}
