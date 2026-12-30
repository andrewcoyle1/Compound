import { Button, Circle, HStack, Image, Label, ProgressView, RNHostView, Spacer, Text, VStack, ZStack } from '@expo/ui/swift-ui';
import {
  accessibilityAddTraits,
  accessibilityElement,
  accessibilityHidden,
  accessibilityLabel,
  accessibilityValue,
  aspectRatio,
  background,
  buttonStyle,
  clipShape,
  contentShape,
  disabled,
  font,
  foregroundStyle,
  frame,
  glassEffect,
  lineLimit,
  listRowBackground,
  listRowInsets,
  monospacedDigit,
  padding,
  resizable,
  shapes,
  tint,
  type ShapeStyle,
  type ViewModifier,
} from '@expo/ui/swift-ui/modifiers';
import type { ComponentProps, ReactElement, ReactNode } from 'react';
import { Image as RNImage, type ColorValue, type ImageSourcePropType } from 'react-native';

import { formatNumber, t } from '@/l10n';

import { exercisePicture } from './exercisePictures';
import { Colors, ControlSize, IconSize, Ink, Spacing, Tinted, Type } from './tokens';
import { Symbol } from './symbols';

export type SymbolName = NonNullable<ComponentProps<typeof Image>['systemName']>;

/** An SF Symbol at a size that is not a text style's. */
export function Glyph({ name, size = IconSize.medium, style = Colors.accent }: { name: SymbolName; size?: number; style?: ShapeStyle }) {
  return <Image systemName={name} modifiers={[font({ size }), foregroundStyle(style), accessibilityHidden(true)]} />;
}

/** A picture bundled with the app, scaled to fit the frame it is given. */
export function BundledImage({ source, modifiers = [] }: { source: ImageSourcePropType; modifiers?: ViewModifier[] }) {
  return (
    <Image
      uiImage={RNImage.resolveAssetSource(source)?.uri}
      modifiers={[resizable(), aspectRatio({ contentMode: 'fit' }), ...modifiers, accessibilityHidden(true)]}
    />
  );
}

type ListRowProps = {
  title: string;
  subtitle?: string;
  /** Lines of the subtitle before it is cut off. */
  subtitleLines?: number;
  systemImage?: SymbolName;
  tint?: ColorValue;
  /** An exercise's picture in place of the symbol. */
  picture?: { name: string; image?: string };
  accessory?: ReactNode;
};

/** The standard list row: a leading symbol, a title over a detail, and something trailing. */
export function ListRow({ title, subtitle, subtitleLines = 2, systemImage, tint: ink = Colors.accent, picture, accessory }: ListRowProps) {
  return (
    <HStack spacing={Spacing.m}>
      {systemImage ? (
        <Image
          systemName={systemImage}
          modifiers={[
            resizable(),
            aspectRatio({ contentMode: 'fit' }),
            foregroundStyle(ink),
            frame({ width: ControlSize.icon, height: ControlSize.icon }),
            accessibilityHidden(true),
          ]}
        />
      ) : null}
      {picture ? <ExerciseDisc {...picture} size={ControlSize.thumbnail} /> : null}
      <VStack alignment="leading" spacing={Spacing.xxs} modifiers={[frame({ maxWidth: Infinity, alignment: 'leading' })]}>
        <Text modifiers={[Type.rowTitle, foregroundStyle(Ink.primary)]}>{title}</Text>
        {subtitle ? <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary), lineLimit(subtitleLines)]}>{subtitle}</Text> : null}
      </VStack>
      {accessory}
    </HStack>
  );
}

interface IconLineProps {
  title: string;
  systemImage: SymbolName;
  /** The symbol's color, where the words keep their own: green and orange words are hard to read on white. */
  iconInk?: ColorValue;
  modifiers?: ViewModifier[];
}

/** A symbol and a line of text. A `Label` in a list sets them as far apart as a row's. */
export const IconLine = ({ title, systemImage, iconInk, modifiers = [] }: IconLineProps) => (
  <HStack spacing={Spacing.xs} modifiers={modifiers}>
    {/* An image takes no font from around it. */}
    <Image systemName={systemImage} modifiers={[modifiers.find(({ $type }) => $type === 'font') ?? Type.rowTitle, ...(iconInk ? [foregroundStyle(iconInk)] : []), accessibilityHidden(true)]} />
    <Text>{title}</Text>
  </HStack>
);

/** Modifiers for a list row that draws no card of its own. */
export const bareRow = [listRowBackground(Colors.clear), listRowInsets({ top: 0, leading: 0, bottom: 0, trailing: 0 })];

/** What a row is set to, or came to, at its trailing edge. */
export const RowValue = ({ children }: { children: string }) => (
  <Text modifiers={[Type.rowTitle, foregroundStyle(Ink.secondary), monospacedDigit()]}>{children}</Text>
);

export function Chevron() {
  return <Image systemName={Symbol.chevron} modifiers={[Type.rowDetailStrong, foregroundStyle(Ink.tertiary), accessibilityHidden(true)]} />;
}

type ListRowButtonProps = ListRowProps & {
  onPress: () => void;
  value?: string;
  /** Beside the chevron. */
  detail?: string;
  modifiers?: ViewModifier[];
};

/** A row that acts as one button. */
export function ListRowButton({ onPress, value, detail, modifiers = [], ...row }: ListRowButtonProps) {
  const chevron = detail ? (
    <HStack spacing={Spacing.s}>
      <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary)]}>{detail}</Text>
      <Chevron />
    </HStack>
  ) : (
    <Chevron />
  );
  return (
    <Button onPress={onPress} modifiers={[buttonStyle('plain'), ...(value ? [accessibilityValue(value)] : []), ...modifiers]}>
      <HStack modifiers={[contentShape(shapes.rectangle())]}>
        <ListRow {...row} accessory={row.accessory ?? chevron} />
      </HStack>
    </Button>
  );
}

type ChipProps = { text: string; systemImage?: SymbolName; ink?: ShapeStyle; iconInk?: ShapeStyle; fill?: ColorValue };

/** A small tinted capsule: a state, a kind or a filter. */
export function Chip({ text, systemImage, ink = Colors.accent, iconInk = ink, fill = Tinted.accent }: ChipProps) {
  return (
    <HStack
      spacing={Spacing.xs}
      modifiers={[
        Type.labelStrong,
        foregroundStyle(ink),
        padding({ horizontal: Spacing.s, vertical: Spacing.xs }),
        background(fill, shapes.capsule()),
        accessibilityElement('combine'),
      ]}>
      {systemImage ? <Image systemName={systemImage} modifiers={[Type.labelStrong, foregroundStyle(iconInk)]} /> : null}
      <Text modifiers={[monospacedDigit(), lineLimit(1)]}>{text}</Text>
    </HStack>
  );
}

/** One of a few choices, or a thing switched on: filled with the accent while it is. */
export const ChoiceChip = ({ text, isOn, onPress }: { text: string; isOn: boolean; onPress: () => void }) => (
  <Button onPress={onPress} modifiers={[buttonStyle('plain'), ...(isOn ? [accessibilityAddTraits(['isSelected'])] : [])]}>
    <HStack modifiers={[frame({ minWidth: ControlSize.row, minHeight: ControlSize.row }), contentShape(shapes.rectangle())]}>
      <Chip text={text} ink={isOn ? Colors.onAccent : Ink.primary} fill={isOn ? Colors.accent : Tinted.secondary} />
    </HStack>
  </Button>
);

type BarChipProps = { title: string; systemImage: SymbolName; isActive: boolean; count?: number };

/** A choice in a bar of them, or a menu's label: glass, filled with the accent while it is on. */
export function BarChip({ title, systemImage, isActive, count = 0 }: BarChipProps) {
  return (
    <HStack
      spacing={Spacing.xs}
      modifiers={[
        Type.rowTitle,
        lineLimit(1),
        foregroundStyle(isActive ? Colors.onAccent : Ink.primary),
        padding({ horizontal: Spacing.m }),
        frame({ minHeight: ControlSize.row }),
        glassEffect({ glass: { variant: 'regular', interactive: true, ...(isActive ? { tint: Colors.accent } : {}) } }),
        accessibilityElement('combine'),
      ]}>
      <Image systemName={systemImage} modifiers={[Type.rowTitle]} />
      <Text>{title}</Text>
      {count > 0 ? (
        <Text modifiers={[Type.label, padding({ horizontal: Spacing.xs }), background(Tinted.onAccent, shapes.capsule()), clipShape('capsule')]}>{formatNumber(count)}</Text>
      ) : null}
    </HStack>
  );
}

/** A number over what it counts. */
export function Stat({ value, label, alignment = 'leading' }: { value: string; label: string; alignment?: 'leading' | 'center' | 'trailing' }) {
  return (
    <VStack
      alignment={alignment}
      spacing={Spacing.xxs}
      modifiers={[accessibilityElement('ignore'), accessibilityLabel(label), accessibilityValue(value)]}>
      <Text modifiers={[Type.metricSmall, monospacedDigit()]}>{value}</Text>
      <Text modifiers={[Type.label, foregroundStyle(Ink.secondary)]}>{label}</Text>
    </VStack>
  );
}

type CallToActionProps = {
  onPress: () => void;
  isPrimary?: boolean;
  isDisabled?: boolean;
} & (
  | { label: string; children?: undefined }
  /** `label` is what VoiceOver says when the content alone doesn't. */
  | { label?: string; children: ReactElement | ReactElement[] }
);

/** The full-width button at the foot of a screen: prominent glass, or plain glass beside it. */
export function CallToActionButton({ onPress, children, isPrimary = true, isDisabled = false, label }: CallToActionProps) {
  return (
    <Button
      onPress={onPress}
      modifiers={[
        buttonStyle(isPrimary ? 'glassProminent' : 'glass'),
        disabled(isDisabled),
        ...(label ? [accessibilityLabel(label)] : []),
      ]}>
      <HStack
        spacing={Spacing.s}
        modifiers={[
          Type.rowTitleStrong,
          foregroundStyle(isPrimary ? Colors.onAccent : Colors.accent),
          padding({ vertical: Spacing.m }),
          frame({ maxWidth: Infinity }),
        ]}>
        {children ?? <Text modifiers={[Type.rowTitleStrong]}>{label}</Text>}
      </HStack>
    </Button>
  );
}

/** For a bordered button that isn't the main one. Its label sets its own ink, or it would take the faint tint. */
export const bordered = [buttonStyle('bordered'), tint(Colors.quiet)];

type QuietButtonProps = { label: string; systemImage?: SymbolName; role?: 'destructive'; onPress: () => void; modifiers?: ViewModifier[] };

/** A button that isn't the main one: the system's bordered button, faintly filled, with a label in full ink. */
export const QuietButton = ({ label, systemImage, role, onPress, modifiers = [] }: QuietButtonProps) => (
  <Button role={role} onPress={onPress} modifiers={[...bordered, ...modifiers]}>
    <Label title={label} systemImage={systemImage} modifiers={[foregroundStyle(role ? Colors.danger : Ink.primary)]} />
  </Button>
);

/** The first letters of a name's first two words: "Barbell Bench Press" is "BB". */
export const initials = (name: string) =>
  name
    .split(' ')
    .map((word) => [...word][0] ?? '')
    .filter((letter) => /^\p{L}$/u.test(letter))
    .slice(0, 2)
    .join('')
    .toUpperCase();

/** An exercise's round picture, or its initials, ringed with the surface so overlapping ones stay apart. */
export function ExerciseDisc({ name, image, size: side = 100 }: { name: string; image?: string; size?: number }) {
  const size = frame({ maxWidth: side, maxHeight: side });
  const ring = [clipShape('circle'), padding({ all: Spacing.xxs }), background(Colors.surface, shapes.circle()), accessibilityHidden(true)];
  const picture = exercisePicture(image);
  if (typeof picture === 'number') {
    return <BundledImage source={picture} modifiers={[size, background(Colors.canvas, shapes.circle()), ...ring]} />;
  }
  return (
    <ZStack modifiers={[aspectRatio({ ratio: 1, contentMode: 'fit' }), size, ...ring]}>
      <Circle modifiers={[foregroundStyle(Colors.canvas)]} />
      <InitialsOrPicture name={name} picture={picture} />
    </ZStack>
  );
}

/** An exercise's square picture, or its initials. */
export function ExercisePicture({ name, image, side }: { name: string; image?: string; side: number }) {
  const size = frame({ width: side, height: side });
  const picture = exercisePicture(image);
  if (typeof picture === 'number') return <BundledImage source={picture} modifiers={[size]} />;
  return (
    <ZStack modifiers={[size, accessibilityHidden(true)]}>
      <InitialsOrPicture name={name} picture={picture} />
    </ZStack>
  );
}

function InitialsOrPicture({ name, picture }: { name: string; picture?: ImageSourcePropType }) {
  return (
    <>
      <Text modifiers={[Type.sectionTitle, foregroundStyle(Ink.secondary)]}>{initials(name)}</Text>
      {/* Expo's own image view fetches a web address on the main thread, which would freeze the screen. */}
      {picture ? (
        <RNHostView>
          <RNImage source={picture} style={{ width: '100%', height: '100%' }} resizeMode="cover" />
        </RNHostView>
      ) : null}
    </>
  );
}

/** A wait that fills the screen. */
export function LoadingView() {
  return <ProgressView modifiers={[accessibilityLabel(t('launchLoading')), frame({ maxWidth: Infinity, maxHeight: Infinity })]} />;
}

export { Spacer };
