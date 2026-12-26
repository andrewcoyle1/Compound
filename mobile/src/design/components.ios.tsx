import { Button, Circle, HStack, Image, ProgressView, RNHostView, Spacer, Text, VStack, ZStack } from '@expo/ui/swift-ui';
import {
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
  lineLimit,
  monospacedDigit,
  padding,
  resizable,
  shapes,
  type ShapeStyle,
  type ViewModifier,
} from '@expo/ui/swift-ui/modifiers';
import type { ComponentProps, ReactElement, ReactNode } from 'react';
import { Image as RNImage, type ColorValue, type ImageSourcePropType } from 'react-native';

import { t } from '@/l10n';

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
  systemImage?: SymbolName;
  tint?: ColorValue;
  /** An exercise's picture in place of the symbol. */
  picture?: { name: string; image?: string };
  accessory?: ReactNode;
};

/** The standard list row: a leading symbol, a title over a detail, and something trailing. */
export function ListRow({ title, subtitle, systemImage, tint = Colors.accent, picture, accessory }: ListRowProps) {
  return (
    <HStack spacing={Spacing.m}>
      {systemImage ? (
        <Image
          systemName={systemImage}
          modifiers={[
            resizable(),
            aspectRatio({ contentMode: 'fit' }),
            foregroundStyle(tint),
            frame({ width: ControlSize.icon, height: ControlSize.icon }),
            accessibilityHidden(true),
          ]}
        />
      ) : null}
      {picture ? <ExerciseDisc {...picture} size={ControlSize.thumbnail} /> : null}
      <VStack alignment="leading" spacing={Spacing.xxs} modifiers={[frame({ maxWidth: Infinity, alignment: 'leading' })]}>
        <Text modifiers={[Type.rowTitle, foregroundStyle(Ink.primary)]}>{title}</Text>
        {subtitle ? <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary), lineLimit(2)]}>{subtitle}</Text> : null}
      </VStack>
      {accessory}
    </HStack>
  );
}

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
          foregroundStyle(isPrimary ? Colors.onAccent : Colors.accent),
          padding({ vertical: Spacing.m }),
          frame({ maxWidth: Infinity }),
        ]}>
        {children ?? <Text modifiers={[Type.rowTitle]}>{label}</Text>}
      </HStack>
    </Button>
  );
}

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
      <Text modifiers={[Type.sectionTitle, foregroundStyle(Ink.secondary)]}>{initials(name)}</Text>
      {/* Expo's own image view fetches a web address on the main thread, which would freeze the screen. */}
      {picture ? (
        <RNHostView>
          <RNImage source={picture} style={{ width: '100%', height: '100%' }} resizeMode="cover" />
        </RNHostView>
      ) : null}
    </ZStack>
  );
}

/** A wait that fills the screen. */
export function LoadingView() {
  return <ProgressView modifiers={[accessibilityLabel(t('launchLoading')), frame({ maxWidth: Infinity, maxHeight: Infinity })]} />;
}

export { Spacer };
