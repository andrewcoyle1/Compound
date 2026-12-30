import { links, parseLink } from '@/features/notifications/links';

/** Links into the app are its own (`links.ts`), not Expo Router's paths. They wait for someone to be signed in. */
export function redirectSystemPath({ path, initial }: { path: string; initial: boolean }) {
  if (!path.includes('://')) return path;
  links.hold(parseLink(path));
  return initial ? '/' : null;
}
