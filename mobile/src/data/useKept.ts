import { useState } from 'react';

import { deviceStore } from './deviceStore';

/** A value kept on the device that the screen shows. */
export function useKept(key: string): [string | undefined, (value: string) => void] {
  const [kept, setKept] = useState(() => ({ key, value: deviceStore.get(key) }));
  if (kept.key !== key) setKept({ key, value: deviceStore.get(key) });
  return [
    kept.value,
    (value) => {
      deviceStore.set(key, value);
      setKept({ key, value });
    },
  ];
}
