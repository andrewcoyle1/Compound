//
//  Typography.swift
//  Compound
//

import SwiftUI

/// The type ramp. Every token is built on a text style, so it scales with Dynamic Type.
///
/// | Token | Use |
/// |---|---|
/// | `display` | Hero numbers, onboarding headings |
/// | `metricLarge` | A card's headline number |
/// | `metric` | A stat value |
/// | `metricSmall` | A compact stat, a row's trailing value |
/// | `sectionTitle` | Card and section titles |
/// | `rowTitle` | List row title (17 pt at the default size) |
/// | `rowDetail` | Row subtitle, with `.secondary` (15 pt at the default size) |
/// | `label` | Stat labels and chips, with `.secondary` |
///
/// Change weight through the token or `.fontWeight(_:)`, never `.bold()` on top of a token.
/// Symbols take their size from `.iconSize(_:)`, not `.font(.system(size:))`, which is allowed
/// only in share cards and the widget.
extension Font {
    static let display = Font.system(.largeTitle, design: .rounded, weight: .bold)
    static let metricLarge = Font.system(.title, design: .rounded, weight: .semibold).monospacedDigit()
    static let metric = Font.system(.title3, design: .rounded, weight: .semibold).monospacedDigit()
    static let metricSmall = Font.system(.subheadline, design: .rounded, weight: .semibold).monospacedDigit()
    static let sectionTitle = Font.headline
    static let rowTitle = Font.body
    static let rowDetail = Font.subheadline
    static let label = Font.caption
}

/// Symbol sizes at the default Dynamic Type size. `.iconSize(_:)` scales them with the user's
/// setting.
///
/// - `small` (17): inline with body text, row accessories.
/// - `medium` (24): a row's leading glyph, toolbar-sized glyphs.
/// - `large` (44): a card's feature glyph.
/// - `hero` (64): empty states and onboarding illustrations.
enum IconSize: CaseIterable {
    case small, medium, large, hero

    var points: CGFloat {
        switch self {
        case .small: return 17
        case .medium: return 24
        case .large: return 44
        case .hero: return 64
        }
    }
}

extension View {
    /// Sizes an SF Symbol (or any text) to `size`, scaled with Dynamic Type.
    func iconSize(_ size: IconSize) -> some View {
        modifier(IconSizeModifier(size: size))
    }
}

private struct IconSizeModifier: ViewModifier {
    @ScaledMetric private var points: CGFloat

    init(size: IconSize) {
        _points = ScaledMetric(wrappedValue: size.points, relativeTo: .body)
    }

    func body(content: Content) -> some View {
        content.font(.system(size: points))
    }
}

// MARK: - Plates

/// The plates style's type: rounded heavy figures, and Apple's text styles for words. Apply it with
/// `.plateFont(_:)`. Each scales with the text style nearest to it, except `hero`, which its stage has
/// to fit, and `poster`, whose size is worked out for the words.
enum PlateFont: CaseIterable {
    /// A stage's one figure (104, fixed).
    case hero
    /// A big plate's figure (60).
    case figureHuge
    /// The foot card's figure (42).
    case footFigure
    /// A plate's figure (34).
    case figureLarge
    /// 24
    case figure
    /// 20
    case figureSmall
    /// 15
    case figureMini
    /// A pushed screen's title (22).
    case title
    /// The name on a plate (17).
    case plateTitle
    /// A button's label (17).
    case action
    /// Reading text (17).
    case body
    /// The line under a figure (15).
    case detail
    case detailStrong
    /// Captions and units (13).
    case note
    case noteStrong

    var size: CGFloat {
        switch self {
        case .hero: return 104
        case .figureHuge: return 60
        case .footFigure: return 42
        case .figureLarge: return 34
        case .figure: return 24
        case .title: return 22
        case .figureSmall: return 20
        case .plateTitle, .action, .body: return 17
        case .figureMini, .detail, .detailStrong: return 15
        case .note, .noteStrong: return 13
        }
    }

    var weight: Font.Weight {
        switch self {
        case .hero, .figureHuge, .footFigure, .figureLarge, .figure, .figureSmall: return .heavy
        case .figureMini, .title, .plateTitle, .detailStrong, .noteStrong: return .bold
        case .action: return .semibold
        case .detail, .note: return .medium
        case .body: return .regular
        }
    }

    var isFigure: Bool {
        switch self {
        case .hero, .figureHuge, .footFigure, .figureLarge, .figure, .figureSmall, .figureMini: return true
        default: return false
        }
    }

    var textStyle: Font.TextStyle {
        switch self {
        case .hero, .figureHuge, .footFigure, .figureLarge: return .largeTitle
        case .figure, .title: return .title2
        case .figureSmall: return .title3
        case .plateTitle, .action, .body: return .body
        case .figureMini, .detail, .detailStrong: return .subheadline
        case .note, .noteStrong: return .footnote
        }
    }

    /// The unit beside a figure is about half its size.
    var unit: PlateFont {
        switch self {
        case .hero: return .figure
        case .figureHuge: return .figureSmall
        case .footFigure, .figureLarge: return .detailStrong
        default: return .noteStrong
        }
    }
}

extension View {
    func plateFont(_ font: PlateFont) -> some View {
        modifier(PlateFontModifier(font: font))
    }

    /// Up to `count` lines, or as many as the words need at the accessibility sizes, where a limit cuts
    /// them off.
    func plateLines(_ count: Int) -> some View {
        modifier(PlateLinesModifier(count: count))
    }

    /// A stage's title at the size its words fit, from `PosterText`. Fixed.
    func posterFont(size: CGFloat) -> some View {
        font(.system(size: size, weight: .heavy))
    }
}

private struct PlateLinesModifier: ViewModifier {
    let count: Int
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func body(content: Content) -> some View {
        content.lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : count)
    }
}

private struct PlateFontModifier: ViewModifier {
    let font: PlateFont
    @ScaledMetric private var points: CGFloat

    init(font: PlateFont) {
        self.font = font
        _points = ScaledMetric(wrappedValue: font.size, relativeTo: font.textStyle)
    }

    func body(content: Content) -> some View {
        let size = font == .hero ? font.size : points
        if font.isFigure {
            content
                .font(.system(size: size, weight: font.weight, design: .rounded))
                .monospacedDigit()
        } else {
            content.font(.system(size: size, weight: font.weight))
        }
    }
}

// MARK: - Preview

private struct TypographyPreview: View {
    var body: some View {
        List {
            Section("Type ramp") {
                Text("1,850").font(.display)
                Text("1,850 kcal").font(.metricLarge)
                Text("82.5 kg").font(.metric)
                Text("8 reps").font(.metricSmall)
                Text("Section title").font(.sectionTitle)
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text("Row title").font(.rowTitle)
                    Text("Row detail").font(.rowDetail).foregroundStyle(.secondary)
                }
                Text("Label").font(.label).foregroundStyle(.secondary)
            }
            Section("Icon sizes") {
                HStack(alignment: .bottom, spacing: Spacing.l) {
                    ForEach(IconSize.allCases, id: \.self) { size in
                        Image(systemName: Symbol.workout).iconSize(size)
                    }
                }
                .foregroundStyle(.tint)
            }
        }
    }
}

#Preview("Typography, light") {
    TypographyPreview().preferredColorScheme(.light)
}

#Preview("Typography, dark") {
    TypographyPreview().preferredColorScheme(.dark)
}

#Preview("Typography, accessibility size") {
    TypographyPreview().dynamicTypeSize(.accessibility3)
}
