import { Host, NavigationDestination, NavigationStack } from '@expo/ui/swift-ui';
import { tint } from '@expo/ui/swift-ui/modifiers';
import { type ReactNode, createContext, useContext, useEffect, useMemo, useRef, useState } from 'react';

import { Colors } from '@/design/tokens';

/** A screen a tab can push, and what it needs to know. */
export type Route =
  | { screen: 'weeklyReview'; week: string }
  | { screen: 'workoutHistory' }
  | { screen: 'workoutDetail'; sessionId: string };

type Navigation = { push: (route: Route) => void; pop: () => void };

const NavigationContext = createContext<Navigation>({ push: () => undefined, pop: () => undefined });

/** Pushes a screen onto the tab's own stack. */
export const useNavigation = () => useContext(NavigationContext);

/**
 * A tab: its first screen, with the system's navigation bar, Back button and swipe for those pushed on it.
 * `opens` is a screen to push at once. `render` draws a pushed screen; it is given by `screens.tsx`, so screens can push one another.
 */
export function NavigationTab({ children, render, opens }: { children: ReactNode; render: (route: Route) => ReactNode; opens?: Route }) {
  const [path, setPath] = useState<string[]>([]);
  // Outlives the path, so a screen on its way out keeps its content until it is gone.
  const [mounted, setMounted] = useState<string[]>([]);
  const latest = useRef(path);
  latest.current = path;

  const navigation = useMemo<Navigation>(
    () => ({
      push(route) {
        const value = JSON.stringify(route);
        if (latest.current.at(-1) === value) return;
        setMounted([...new Set([...latest.current, value])]);
        // Its content goes first, so the screen slides in with its title.
        requestAnimationFrame(() => setPath((current) => [...current, value]));
      },
      pop: () => setPath((current) => current.slice(0, -1)),
    }),
    [],
  );

  const opening = useRef(opens);
  useEffect(() => {
    if (opening.current) navigation.push(opening.current);
    opening.current = undefined;
  }, [navigation]);

  return (
    <NavigationContext value={navigation}>
      <Host style={{ flex: 1 }}>
        <NavigationStack path={path} onPathChange={setPath} modifiers={[tint(Colors.accent)]}>
          {children}
          {mounted.map((value) => (
            <NavigationDestination key={value} value={value}>
              {render(JSON.parse(value) as Route)}
            </NavigationDestination>
          ))}
        </NavigationStack>
      </Host>
    </NavigationContext>
  );
}
