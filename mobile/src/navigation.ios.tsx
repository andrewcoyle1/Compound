import { BottomSheet, Button, Group, Host, NavigationDestination, NavigationStack, Toolbar, ToolbarItem } from '@expo/ui/swift-ui';
import { navigationBarTitleDisplayMode, navigationTitle, presentationDetents, presentationDragIndicator, tint } from '@expo/ui/swift-ui/modifiers';
import { type ReactNode, createContext, useContext, useEffect, useMemo, useRef, useState } from 'react';

import { type EventParameters, trackScreen } from '@/data/analytics';
import { Colors } from '@/design/tokens';
import { PlatePage, ReadableWidth } from '@/design/views';

import { type TabName, places } from '@/features/notifications/links';

import type { Route, Sheet } from './routes';
import { screenNames, screenParameters, sheetNames } from './screenNames';

type Navigation = { push: (route: Route) => void; pop: () => void; present: (sheet: Sheet) => void };

/** Closes a sheet, and does `then` once it is gone: another can't open before. */
export type SheetClose = (then?: () => void) => void;

const NavigationContext = createContext<Navigation>({ push: () => undefined, pop: () => undefined, present: () => undefined });

/** Pushes a screen onto the tab's own stack, or opens a sheet over it. */
export const useNavigation = () => useContext(NavigationContext);

type Path<T> = { path: string[]; mounted: string[]; setPath: (path: string[]) => void; push: (...values: T[]) => void; pop: () => void };

/** The screens pushed on a stack, each as JSON of what it is given. */
export function usePath<T>(): Path<T> {
  const [path, setPath] = useState<string[]>([]);
  // Outlives the path, so a screen on its way out keeps its content until it is gone.
  const [mounted, setMounted] = useState<string[]>([]);
  const latest = useRef(path);
  latest.current = path;
  const actions = useMemo(
    () => ({
      /** Several at once slide in as the last, over the others. */
      push(...pushed: T[]) {
        const values = pushed.map((value) => JSON.stringify(value));
        if (latest.current.at(-1) === values.at(-1)) return;
        setMounted([...new Set([...latest.current, ...values])]);
        // Its content goes first, so the screen slides in with its title.
        requestAnimationFrame(() => setPath((current) => [...current, ...values]));
      },
      pop: () => setPath((current) => current.slice(0, -1)),
    }),
    [],
  );
  return { path, mounted, setPath, ...actions };
}

type PathStackProps<T> = { path: Path<T>; render: (value: T) => ReactNode; isDashboard?: boolean; /** The card a screen opens out of, by its `plateId`. Otherwise it slides in. */ plateOf?: (value: T) => string | undefined; children: ReactNode };

/** The system's navigation stack over a path. */
export function PathStack<T>({ path: { path, mounted, setPath }, render, isDashboard, plateOf, children }: PathStackProps<T>) {
  const page = (value: T) => {
    const plateId = plateOf?.(value);
    const content = <ReadableWidth>{render(value)}</ReadableWidth>;
    return plateId ? <PlatePage plateId={plateId}>{content}</PlatePage> : content;
  };
  return (
    <NavigationStack path={path} onPathChange={setPath} modifiers={[tint(Colors.accent)]}>
      <ReadableWidth isDashboard={isDashboard}>{children}</ReadableWidth>
      {mounted.map((value) => (
        <NavigationDestination key={value} value={value}>
          {page(JSON.parse(value) as T)}
        </NavigationDestination>
      ))}
    </NavigationStack>
  );
}

/** Those with a button at the foot, which half a screen would leave too little over. */
const longSheets: ReadonlySet<Sheet['sheet']> = new Set(['coach', 'paywall', 'checkIn', 'weightGoal', 'dietPlan', 'editProfile', 'report', 'newChallenge', 'importProgram']);

/** Tells analytics that a screen was opened. */
function Seen({ view, parameters, children }: { view: string; parameters?: EventParameters; children: ReactNode }) {
  const opened = useRef(parameters);
  useEffect(() => trackScreen(view, opened.current), [view]);
  return children;
}

type NavigationTabProps = {
  /** The tab this is, for what links ask of it. */
  name?: TabName;
  /** Its first screen has cards side by side on an iPad. */
  isDashboard?: boolean;
  children: ReactNode;
  render: (route: Route) => ReactNode;
  renderSheet: (sheet: Sheet, onClose: SheetClose) => ReactNode;
  opens?: Route;
  opensSheet?: Sheet;
};

/**
 * A tab: its first screen, with the system's navigation bar, Back button and swipe for those pushed on it.
 * `opens` is a screen to push at once, and `opensSheet` a sheet. `render` and `renderSheet` draw them; they are given by `screens.tsx`, so screens can push one another.
 */
export const NavigationTab = (props: NavigationTabProps) => (
  <Host style={{ flex: 1 }}>
    <NavigationScreens {...props} />
  </Host>
);

/** The same inside a sheet, which is in a host already. */
export function NavigationScreens({ children, render, opens, isDashboard, ...sheets }: NavigationTabProps) {
  const path = usePath<Route>();
  const { push, pop } = path;
  const opening = useRef(opens);
  useEffect(() => {
    if (opening.current) push(opening.current);
    opening.current = undefined;
  }, [push]);
  return (
    <SheetPresenter {...sheets} push={push} pop={pop}>
      <PathStack
        plateOf={(route) => (route.screen === 'mealDetail' && route.opensFrom ? route.mealId : undefined)}
        path={path}
        isDashboard={isDashboard}
        render={(route) => <Seen view={screenNames[route.screen]} parameters={screenParameters(route)}>{render(route)}</Seen>}>
        {children}
      </PathStack>
    </SheetPresenter>
  );
}

type SheetPresenterProps = Pick<NavigationTabProps, 'name' | 'children' | 'renderSheet' | 'opensSheet'> & { push?: (...routes: Route[]) => void; pop?: () => void };
const nowhere = () => undefined;

/** Opens sheets over its children. A sheet that opens another and has no screens to push needs only this. */
export function SheetPresenter({ name, children, renderSheet, opensSheet, push = nowhere, pop = nowhere }: SheetPresenterProps) {
  const [isPresented, setIsPresented] = useState(false);
  // Outlives the sheet's closing, so it doesn't empty on its way out.
  const [sheet, setSheet] = useState<Sheet>();
  const afterClose = useRef<() => void>(undefined);
  const close: SheetClose = (then) => {
    afterClose.current = then;
    setIsPresented(false);
  };

  const navigation = useMemo<Navigation>(
    () => ({
      push,
      pop,
      present(next) {
        setSheet(next);
        setIsPresented(true);
      },
    }),
    [push, pop],
  );

  const opening = useRef(opensSheet);
  useEffect(() => {
    if (opening.current) navigation.present(opening.current);
    opening.current = undefined;
  }, [navigation]);

  // What a link opens here. A sheet that is open closes first.
  const isOpen = useRef(isPresented);
  isOpen.current = isPresented;
  useEffect(() => {
    if (!name) return;
    const open = () => {
      const place = places.take(name);
      if (!place) return;
      const go = () => {
        if (place.routes) push(...place.routes);
        if (place.sheet) navigation.present(place.sheet);
      };
      if (!isOpen.current) return go();
      afterClose.current = go;
      setIsPresented(false);
    };
    open();
    return places.watch(name, open);
  }, [name, push, navigation]);

  return (
    <NavigationContext value={navigation}>
      <BottomSheet
        isPresented={isPresented}
        onIsPresentedChange={setIsPresented}
        onDismiss={() => {
          afterClose.current?.();
          afterClose.current = undefined;
        }}
        anchor={children}>
        <Group modifiers={[presentationDetents(sheet && longSheets.has(sheet.sheet) ? ['large'] : ['medium', 'large']), presentationDragIndicator('visible'), tint(Colors.accent)]}>
          {sheet ? <Seen view={sheetNames[sheet.sheet]}>{renderSheet(sheet, close)}</Seen> : null}
        </Group>
      </BottomSheet>
    </NavigationContext>
  );
}

/** A sheet of one page, with its title, and a Close button where it can be closed. `actions` are toolbar items. */
export const SheetPage = ({ title, onClose, actions, children }: { title: string; onClose?: () => void; actions?: ReactNode; children: ReactNode }) => (
  <NavigationStack>
    <Group modifiers={[navigationTitle(title), navigationBarTitleDisplayMode('inline')]}>
      {onClose ? (
        <CloseBar onClose={onClose} actions={actions}>
          {children}
        </CloseBar>
      ) : (
        children
      )}
    </Group>
  </NavigationStack>
);

/** A Close button on the first screen of a sheet. */
export const CloseBar = ({ onClose, actions, children }: { onClose: () => void; actions?: ReactNode; children: ReactNode }) => (
  <Toolbar>
    {children}
    <Toolbar.Content>
      <ToolbarItem placement="cancellationAction">
        <Button role="close" onPress={onClose} />
      </ToolbarItem>
      {actions}
    </Toolbar.Content>
  </Toolbar>
);
