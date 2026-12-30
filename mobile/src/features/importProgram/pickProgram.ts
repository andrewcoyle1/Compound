import { File } from 'expo-file-system';

import { reportError } from '@/data/store';

import type { PickedFile } from './importProgram';

const kinds = ['application/vnd.openxmlformats-officedocument.spreadsheetml.sheet', 'text/csv', 'application/json'];

/** Asks for a spreadsheet, CSV or JSON file. Nothing when the user changes their mind, and `failed` when it can't be opened. */
export async function pickProgram(): Promise<PickedFile | 'failed' | undefined> {
  try {
    const { result } = await File.pickFileAsync({ mimeTypes: kinds });
    return result ? { name: result.name, bytes: await result.bytes() } : undefined;
  } catch (error) {
    reportError('Could not open a program file', error);
    return 'failed';
  }
}
