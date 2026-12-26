import { Button, HStack, Image, Spacer, Text, VStack } from '@expo/ui/swift-ui';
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
  accessory?: ReactNode;
};

/** The standard list row: a leading symbol, a title over a detail, and something trailing. */
export function ListRow({ title, subtitle, systemImage, tint = Colors.accent, accessory }: ListRowProps) {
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
      <VStack alignment="leading" spacing={Spacing.xxs} modifiers={[frame({ maxWidth: Infinity, alignment: 'leading' })]}>
        <Text modifiers={[Type.rowTitle, foregroundStyle(Ink.primary)]}>{title}</Text>
        {subtitle ? <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary), lineLimit(2)]}>{subtitle}</Text> : null}
      </VStack>
      {accessory}
    </HStack>
  );
}

export function Chevron() {
  return <Image systemName={Symbol.chevron} modifiers={[Type.rowDetailStrong, foregroundStyle(Ink.tertiary), accessibilityHidden(true)]} />;
}

/** A row that acts as one button. */
export function ListRowButton({ onPress, value, ...row }: ListRowProps & { onPress: () => void; value?: string }) {
  return (
    <Button onPress={onPress} modifiers={[buttonStyle('plain'), ...(value ? [accessibilityValue(value)] : [])]}>
      <HStack modifiers={[contentShape(shapes.rectangle())]}>
        <ListRow {...row} accessory={row.accessory ?? <Chevron />} />
      </HStack>
    </Button>
  );
}

type ChipProps = { text: string; systemImage?: SymbolName; ink?: ShapeStyle; fill?: ColorValue };

/** A small tinted capsule: a state, a kind or a filter. */
export function Chip({ text, systemImage, ink = Colors.accent, fill = Tinted.accent }: ChipProps) {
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
      {systemImage ? <Image systemName={systemImage} modifiers={[Type.labelStrong]} /> : null}
      <Text modifiers={[monospacedDigit(), lineLimit(1)]}>{text}</Text>
    </HStack>
  );
}

/** A number over what it counts. */
export function Stat({ value, label, alignment = 'leading' }: { value: string; label: string; alignment?: 'leading' | 'trailing' }) {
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

/** A round picture on the canvas, ringed with the surface so overlapping ones stay apart. */
export function PictureDisc({ source }: { source: ImageSourcePropType }) {
  return (
    <BundledImage
      source={source}
      modifiers={[
        frame({ maxWidth: 100, maxHeight: 100 }),
        background(Colors.canvas, shapes.circle()),
        clipShape('circle'),
        padding({ all: Spacing.xxs }),
        background(Colors.surface, shapes.circle()),
      ]}
    />
  );
}

export { Spacer };
