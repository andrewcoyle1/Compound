import { DynamicColorIOS, PlatformColor } from 'react-native';
import { font } from '@expo/ui/swift-ui/modifiers';

/**
 * The SwiftUI app's design tokens (`Compound/Components/DesignSystem/` at tag `swift-final`):
 * Spacing, Radius, ControlSize, Palette and Typography. Screens use these and no raw values.
 */

export const Spacing = { xxs: 2, xs: 4, s: 8, m: 12, l: 16, xl: 24, xxl: 32 } as const;
/** The widest a screen's content grows. */
export const ContentWidth = { readable: 700, dashboard: 1100 } as const;
export const Radius = { s: 8, m: 12, l: 16, xl: 24 } as const;
export const ControlSize = { icon: 24, /** A day of the week's streak. */ day: 28, /** What logs a meal, on the card at the Nutrition tab's foot. */ foot: 48, small: 32, thumbnail: 40, row: 44, /** An exercise in the workout's strip. */ strip: 52, portrait: 80, /** A face in the circle, and the room it and its name are given. */ face: 52, faceCell: 76, /** About five rows. */ wheel: 150, hero: 180 } as const;
/** A card's chart, a carousel's, and a ring's stroke and widths. */
export const ChartSize = { card: 36, trend: 72, wide: 150, stroke: 12, ring: 92, largeRing: 136, gauge: 170, /** A row's own ring, in place of its check. */ rowRing: 22, rowStroke: 3 } as const;
/** A progress photo's shape, the least it is wide in a grid, the line around a picked one and the one that wipes between two, and the most two are given to be compared in. */
export const PhotoSize = { ratio: 3 / 4, narrowest: 104, picked: 3, divider: 2, widest: 560 } as const;
/**
 * Today's stage: how tall it is, so its button stays put from one moment to the next, its corners, and the widest its content
 * grows. Then an exercise's art, less tall with more under it, how far it runs off the edge, and the room for a title beside it or without it.
 */
export const StageSize = { height: 466, radius: 40, maxWidth: 560, art: 220, artHeight: 300, shortArtHeight: 186, bleed: 34, beside: 190, across: 350, chart: 110, rule: 0.4 } as const;
/** A meal's card on the Nutrition tab: the least it is tall, the room inside it, and the corners of the card at the screen's foot. */
export const PlateSize = { height: 222, inset: 14, footRadius: 32 } as const;
/**
 * The meal logger: the least a food's tile is tall, how wide a usual meal's card is and its mark, how tall a photographed meal is,
 * a tile's − and + (their buttons are 44), and the widest an amount being typed grows.
 */
export const TraySize = { tile: 104, meal: 236, mark: 26, photo: 190, nudge: 32, amount: 160 } as const;
/**
 * How far things travel as they settle into place: the stage's words, the art, which comes from the edge it runs off, a day's
 * cards from their side, and up from below. Then how long each card waits for the one before it, in seconds, how long each food of a
 * meal picked whole does, and how long a logged meal does for the logger to get out of its way.
 */
export const Travel = { stage: 24, art: 64, plate: 44, rise: 18, stagger: 0.045, deal: 0.13, away: 0.35 } as const;
/** The least a card on the Progress tab is tall, so a row of them lines up. */
export const cardHeight = 120;
/** Symbol sizes: a page's dot, an ⓘ, beside body text, a row's leading glyph, a card's glyph, an empty state. */
export const IconSize = { dot: 5, info: 15, small: 17, medium: 24, large: 44, hero: 64 } as const;

const dynamic = (light: string, dark: string) => DynamicColorIOS({ light, dark });

/** iOS 26's system colors, where a translucent version is needed as well as the solid one. */
const system = {
  orange: ['255,141,40', '255,146,48'],
  indigo: ['97,85,245', '109,124,255'],
  yellow: ['255,204,0', '255,214,0'],
  cyan: ['0,192,232', '60,211,254'],
  gray: ['60,60,67', '235,235,245'],
  label: ['0,0,0', '255,255,255'],
} as const;
const wash = ([light, dark]: readonly [string, string], alpha: number, darkAlpha = alpha) =>
  dynamic(`rgba(${light},${alpha})`, `rgba(${dark},${darkAlpha})`);

export const Colors = {
  /** The accent is monochrome: the label color, with its inverse drawn on it. */
  accent: PlatformColor('label'),
  /** The line between rows. */
  separator: PlatformColor('separator'),
  onAccent: dynamic('#FFFFFF', '#000000'),
  clear: 'transparent',
  /** A line over a photo, in light and dark alike. */
  onPhoto: 'white',
  canvas: PlatformColor('systemGroupedBackground'),
  surface: PlatformColor('secondarySystemGroupedBackground'),
  /** A list's row that is up next. Solid, as a row's background replaces its card's. */
  current: dynamic('#F2F2F5', '#2E2E31'),
  fill: PlatformColor('systemFill'),
  secondaryFill: PlatformColor('secondarySystemFill'),
  /** A bordered button's tint, which fills it faintly. In the accent it would look disabled. */
  quiet: PlatformColor('systemGray'),
  success: PlatformColor('systemGreen'),
  warning: PlatformColor('systemOrange'),
  danger: PlatformColor('systemRed'),
  warmup: PlatformColor('systemOrange'),
  personalRecord: PlatformColor('systemYellow'),
  /** The hue of each metric. Data only, never decoration. */
  metric: {
    workouts: PlatformColor('systemOrange'),
    exercises: PlatformColor('systemCyan'),
    calories: PlatformColor('systemBlue'),
    protein: 'rgb(230,102,77)',
    carbs: 'rgb(102,191,128)',
    fat: 'rgb(242,191,51)',
    nutrition: PlatformColor('systemBrown'),
    muscleGroups: PlatformColor('systemIndigo'),
    expenditure: PlatformColor('systemPink'),
    scaleWeight: PlatformColor('systemPurple'),
    bodyFat: PlatformColor('systemTeal'),
    measurements: PlatformColor('systemBrown'),
    goalProgress: PlatformColor('label'),
    steps: PlatformColor('systemMint'),
    habits: 'rgb(204,77,191)',
    vitamins: 'rgb(140,89,179)',
    minerals: 'rgb(242,128,166)',
    otherNutrients: 'rgb(140,199,242)',
  },
} as const;

/** SwiftUI's `tintedSurface(_:)`: a color at 15%, the one fill for chips, badges and tiles. Black at 15% on white looks disabled, so the accent is fainter in the light. */
export const Tinted = {
  accent: wash(system.label, 0.07, 0.15),
  /** On a fill of the accent. */
  onAccent: dynamic('rgba(255,255,255,0.15)', 'rgba(0,0,0,0.15)'),
  secondary: wash(system.gray, 0.09),
  warmup: wash(system.orange, 0.15),
  workouts: wash(system.orange, 0.15),
  exercises: wash(system.cyan, 0.15),
  personalRecord: wash(system.yellow, 0.15),
} as const;

/** The system's label colors. SwiftUI's own `.primary` and `.secondary` fade again inside a list's gray header. */
export const Ink = {
  primary: PlatformColor('label'),
  secondary: PlatformColor('secondaryLabel'),
  tertiary: PlatformColor('tertiaryLabel'),
  quaternary: PlatformColor('quaternaryLabel'),
} as const;

/** The sign-in buttons' shared size: a capsule, no wider than this on an iPad. */
export const SignIn = { height: 56, maxWidth: 408 } as const;
/** Google's branding fixes these colors; they are not the app's. */
export const GoogleButton = {
  fill: dynamic('#FFFFFF', '#131314'),
  ink: dynamic('#000000', '#FFFFFF'),
  border: PlatformColor('separator'),
  /** Google's art has a square border: it is drawn at `art`, cropped to `mark` and given `box` of room. */
  art: 30,
  mark: 15,
  box: 20,
} as const;

/** The type ramp. Every style is a text style, so it follows Dynamic Type. */
export const Type = {
  /** The app's name on the sign-in screen: the one display text that isn't rounded. */
  wordmark: font({ textStyle: 'largeTitle', weight: 'heavy' }),
  /** The stage's title, as large as its words fit, and its figure. Both are past the largest text size already, so they don't grow with it. */
  poster: (size: number) => font({ size, weight: 'heavy' }),
  hero: font({ size: 104, design: 'rounded', weight: 'heavy' }),
  /** A meal's calories on its card, and what the day has left. */
  figure: font({ size: 44, design: 'rounded', weight: 'heavy' }),
  /** The same for one that isn't logged. */
  ghostFigure: font({ size: 32, design: 'rounded', weight: 'heavy' }),
  title: font({ textStyle: 'title2', weight: 'bold' }),
  button: font({ textStyle: 'title3', weight: 'medium' }),
  display: font({ textStyle: 'largeTitle', design: 'rounded', weight: 'bold' }),
  metricLarge: font({ textStyle: 'title', design: 'rounded', weight: 'semibold' }),
  metric: font({ textStyle: 'title3', design: 'rounded', weight: 'semibold' }),
  metricSmall: font({ textStyle: 'subheadline', design: 'rounded', weight: 'semibold' }),
  /** What a figure is out of, beside it. */
  metricOf: font({ textStyle: 'caption', design: 'rounded', weight: 'medium' }),
  pageTitle: font({ textStyle: 'title3', weight: 'semibold' }),
  /** A section of a tab's own screen, as `headerProminence` sets a plain title. */
  tabSection: font({ textStyle: 'title3', weight: 'bold' }),
  sectionTitle: font({ textStyle: 'headline' }),
  rowTitle: font({ textStyle: 'body' }),
  rowTitleStrong: font({ textStyle: 'body', weight: 'semibold' }),
  rowDetail: font({ textStyle: 'subheadline' }),
  formula: font({ textStyle: 'subheadline', design: 'monospaced' }),
  rowDetailStrong: font({ textStyle: 'subheadline', weight: 'semibold' }),
  label: font({ textStyle: 'caption' }),
  labelStrong: font({ textStyle: 'caption', weight: 'semibold' }),
  caption2: font({ textStyle: 'caption2' }),
  caption2Strong: font({ textStyle: 'caption2', weight: 'bold' }),
  doneMark: font({ textStyle: 'title3' }),
  key: font({ textStyle: 'title2' }),
  keyStrong: font({ textStyle: 'title2', weight: 'semibold' }),
} as const;
