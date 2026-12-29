import { Button, HStack, Image, Label, Menu, Rectangle, Spacer, Text, VStack, ZStack } from '@expo/ui/swift-ui';
import {
  Animation, accessibilityElement, accessibilityHidden, accessibilityHint, accessibilityLabel, accessibilityValue, animation, background, buttonStyle, contentShape, contentTransition, controlSize, foregroundStyle, frame, lineLimit,
  minimumScaleFactor, monospacedDigit, offset, padding, shapes,
} from '@expo/ui/swift-ui/modifiers';
import { Fragment, type ReactNode } from 'react';
import type { ColorValue } from 'react-native';
import { useReducedMotion } from 'react-native-reanimated';

import { ChartThumbnail } from '@/design/charts';
import { BundledImage, Stat, type SymbolName, bordered } from '@/design/components';
import type { LargePicture } from '@/design/exercisePictures';
import { Symbol } from '@/design/symbols';
import { Colors, Ink, Radius, Spacing, StageSize, Tinted, Travel, Type } from '@/design/tokens';
import { Entrance, FillBar } from '@/design/views';
import type { Reading } from '@/design/charts';
import { MethodInfoButton } from '@/science/MethodInfoButton';
import type { MethodId } from '@/science/methods';

import { posterSize } from './momentText';

/** What the stage is built from: a big title or figure at the top, something under it, and buttons that stay at the foot. */
export const Stage = ({ children, actions }: { children: ReactNode; actions?: ReactNode }) => (
  <VStack
    alignment="leading"
    spacing={Spacing.l}
    modifiers={[
      padding({ horizontal: Spacing.xl, top: Spacing.xl, bottom: Spacing.xl }),
      frame({ maxWidth: StageSize.maxWidth, minHeight: StageSize.height, alignment: 'topLeading' }),
    ]}>
    {children}
    <Spacer minLength={0} />
    {actions ? <HStack spacing={Spacing.m}>{actions}</HStack> : null}
  </VStack>
);

/** The stage's one main action. */
export const MainAction = ({ label, systemImage, onPress }: { label: string; systemImage?: SymbolName; onPress: () => void }) => (
  <Button onPress={onPress} modifiers={[buttonStyle('borderedProminent'), controlSize('large')]}>
    <Label title={label} systemImage={systemImage} modifiers={[Type.rowTitleStrong, foregroundStyle(Colors.onAccent), frame({ maxWidth: Infinity })]} />
  </Button>
);

/** A quieter one that takes the whole width. */
export const WideAction = ({ label, hint, onPress }: { label: string; hint?: string; onPress: () => void }) => (
  <Button onPress={onPress} modifiers={[...bordered, controlSize('large'), ...(hint ? [accessibilityHint(hint)] : [])]}>
    <Text modifiers={[Type.rowTitleStrong, foregroundStyle(Ink.primary), lineLimit(1), minimumScaleFactor(0.75), frame({ maxWidth: Infinity })]}>{label}</Text>
  </Button>
);

const Poster = ({ title, width }: { title: string; width: number }) => (
  <Text modifiers={[Type.poster(posterSize(title, width)), foregroundStyle(Ink.primary), lineLimit(3), minimumScaleFactor(0.5)]}>{title}</Text>
);

export const Message = ({ children }: { children: string }) => <Text modifiers={[Type.rowTitle, foregroundStyle(Ink.secondary)]}>{children}</Text>;

type TitledProps = {
  title: string;
  lines?: readonly string[];
  art?: LargePicture;
  /** With more under it than a line. */
  isShort?: boolean;
  /** Opens what it is about. */
  onOpen?: () => void;
  hint?: string;
};

/** A title, a few short lines and, beside them and off the edge, an exercise's art. */
export function Titled({ title, lines = [], art, isShort = false, onOpen, hint }: TitledProps) {
  const height = isShort ? StageSize.shortArtHeight : StageSize.artHeight;
  const words = (
    <VStack alignment="leading" spacing={Spacing.m} modifiers={[art ? frame({ width: StageSize.beside, alignment: 'leading' }) : frame({ maxWidth: Infinity, alignment: 'leading' })]}>
      <Poster title={title} width={art ? StageSize.beside : StageSize.across} />
      {lines.length > 0 ? (
        <VStack alignment="leading" spacing={Spacing.xxs}>
          {lines.map((line, index) => (
            <Text key={line} modifiers={[index === 0 ? Type.rowTitleStrong : Type.rowTitle, foregroundStyle(index === 0 ? Ink.primary : Ink.secondary)]}>
              {line}
            </Text>
          ))}
        </VStack>
      ) : null}
    </VStack>
  );
  const content = art ? (
    <ZStack alignment="topLeading" modifiers={[frame({ maxWidth: Infinity, minHeight: height, alignment: 'topLeading' })]}>
      <HStack modifiers={[frame({ maxWidth: Infinity, alignment: 'trailing' }), offset({ x: art.canBleed ? StageSize.bleed : Spacing.m }), accessibilityHidden(true)]}>
        <Entrance from={Travel.art}>
          <BundledImage source={art.source} modifiers={[frame({ width: StageSize.art, height, alignment: 'bottomTrailing' })]} />
        </Entrance>
      </HStack>
      {words}
    </ZStack>
  ) : (
    words
  );
  if (!onOpen) return content;
  return (
    <Button onPress={onOpen} modifiers={[buttonStyle('plain'), ...(hint ? [accessibilityHint(hint)] : [])]}>
      <HStack spacing={0} modifiers={[contentShape(shapes.rectangle()), accessibilityElement('combine')]}>{content}</HStack>
    </Button>
  );
}

/** A figure as large as the screen allows, and what it is of. Its digits roll when it changes. */
export function Figure({ value, label, method, detail }: { value: string; label: string; method?: MethodId; detail?: string }) {
  const rolls = useReducedMotion() ? [] : [contentTransition('numericText'), animation(Animation.smooth(), Number(value.replace(/\D/g, '')))];
  return (
    <VStack alignment="leading" spacing={Spacing.xxs}>
      <VStack alignment="leading" spacing={-Spacing.s} modifiers={[accessibilityElement('ignore'), accessibilityLabel(label), accessibilityValue(value)]}>
        <Text modifiers={[Type.hero, foregroundStyle(Ink.primary), monospacedDigit(), lineLimit(1), minimumScaleFactor(0.5), ...rolls]}>{value}</Text>
      </VStack>
      <HStack spacing={Spacing.s}>
        <Text modifiers={[Type.title, foregroundStyle(Ink.primary), accessibilityHidden(true)]}>{label}</Text>
        {method ? <MethodInfoButton method={method} /> : null}
      </HStack>
      {detail ? <Message>{detail}</Message> : null}
    </VStack>
  );
}

/** The system's divider is a pixel tall, and between pixels it can round away to nothing. This one is a little taller and always draws as one. */
const Rule = () => <Rectangle modifiers={[frame({ height: StageSize.rule }), foregroundStyle(Colors.separator), accessibilityHidden(true)]} />;

/** Names and their figures, a line between each. */
export const Lines = ({ rows }: { rows: readonly { name: string; value: string; method?: MethodId }[] }) => (
  <VStack spacing={Spacing.m}>
    {rows.map(({ name, value, method }, index) => (
      <Fragment key={`${index}-${name}`}>
        {index > 0 ? <Rule /> : null}
        <HStack spacing={Spacing.s}>
          <Text modifiers={[Type.rowTitle, foregroundStyle(Ink.primary), lineLimit(1)]}>{name}</Text>
          {method ? <MethodInfoButton method={method} /> : null}
          <Spacer />
          <Text modifiers={[Type.rowTitle, foregroundStyle(Ink.secondary), monospacedDigit()]}>{value}</Text>
        </HStack>
      </Fragment>
    ))}
  </VStack>
);

/** How far something is toward its target. */
export const Meter = ({ name, value, fraction, color }: { name: string; value: string; fraction: number; color: ColorValue }) => (
  <VStack spacing={Spacing.xs} modifiers={[accessibilityElement('ignore'), accessibilityLabel(name), accessibilityValue(value)]}>
    <HStack>
      <Text modifiers={[Type.rowDetailStrong, foregroundStyle(Ink.primary)]}>{name}</Text>
      <Spacer />
      <Text modifiers={[Type.metricSmall, foregroundStyle(Ink.secondary), monospacedDigit()]}>{value}</Text>
    </HStack>
    <FillBar value={fraction} color={color} />
  </VStack>
);

export const WeighInLine = ({ readings, label, value }: { readings: readonly Reading[]; label: string; value: string }) => (
  <ChartThumbnail series={[{ name: label, color: Colors.metric.scaleWeight, readings }]} height={StageSize.chart} label={label} value={value} />
);

export const Stats = ({ stats }: { stats: readonly { value: string; label: string }[] }) => (
  <HStack>
    {stats.map((stat) => (
      <HStack key={stat.label} modifiers={[frame({ maxWidth: Infinity, alignment: 'leading' })]}>
        <Stat {...stat} />
      </HStack>
    ))}
  </HStack>
);

/** A best the workout set. */
export const RecordStrip = ({ children }: { children: string }) => (
  <HStack spacing={Spacing.s} modifiers={[padding({ all: Spacing.m }), frame({ maxWidth: Infinity, alignment: 'leading' }), background(Tinted.personalRecord, shapes.roundedRectangle({ cornerRadius: Radius.m }))]}>
    <Image systemName={Symbol.personalRecord} modifiers={[Type.rowDetailStrong, foregroundStyle(Colors.personalRecord), accessibilityHidden(true)]} />
    <Text modifiers={[Type.rowDetailStrong, foregroundStyle(Ink.primary), lineLimit(1), minimumScaleFactor(0.75)]}>{children}</Text>
  </HStack>
);

/** The line under a goal that also changes it. */
export const GoalMenu = ({ label, method, startsOpen, children }: { label: string; method: MethodId; startsOpen?: boolean; children: ReactNode }) => (
  <HStack spacing={Spacing.s}>
    <Menu
      label={
        <HStack spacing={Spacing.xs}>
          <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary)]}>{label}</Text>
          <Image systemName={Symbol.choose} modifiers={[Type.label, foregroundStyle(Ink.secondary)]} />
        </HStack>
      }>
      {children}
    </Menu>
    <MethodInfoButton method={method} startsOpen={startsOpen} />
  </HStack>
);
