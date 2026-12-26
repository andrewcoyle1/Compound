import Storage from 'expo-sqlite/kv-store';

/** Small things kept on this device only, such as a card the user hid (`device_store` in the Flutter app). */
export interface DeviceStore {
  get(key: string): string | undefined;
  set(key: string, value: string): void;
  remove(key: string): void;
}

export const deviceStore: DeviceStore = {
  get: (key) => Storage.getItemSync(key) ?? undefined,
  set: (key, value) => Storage.setItemSync(key, value),
  remove: (key) => void Storage.removeItemSync(key),
};

export function memoryDeviceStore(): DeviceStore {
  const values = new Map<string, string>();
  return { get: (key) => values.get(key), set: (key, value) => void values.set(key, value), remove: (key) => void values.delete(key) };
}
