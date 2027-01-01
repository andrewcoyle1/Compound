//
//  PlateTokens.swift
//  Compound
//
//  The plates style's colors, sizes and shadows (docs/specs/swiftui/design-system.md). They sit
//  beside the older tokens, which screens not yet redrawn still use.
//

import SwiftUI

// MARK: - Colors

extension Color {
    /// Figures, names and body text.
    static let inkPrimary = Color(uiColor: .label)
    /// The line under a figure, units and captions. Every small gray word in the plates style takes its
    /// color from here. It is Apple's secondary label made just strong enough for 4.5:1 on a card, the
    /// canvas, a gray fill and a done area: Apple's own is 3.4:1 on white. `InkContrastTests` checks it.
    static let inkSecondary = Color(uiColor: UIColor { traits in
        let label = UIColor.secondaryLabel.resolvedColor(with: traits)
        // Increase Contrast darkens the canvas and the fills too, so light needs a little more there.
        let light = traits.accessibilityContrast == .high ? 0.85 : 0.78
        // Never fainter than Apple's, which is stronger with Increase Contrast on.
        return label.withAlphaComponent(max(label.cgColor.alpha, traits.userInterfaceStyle == .dark ? 0.64 : light))
    })
    /// Dashed outlines, a ruler's marks, an empty check. Never words.
    static let inkTertiary = Color(uiColor: .tertiaryLabel)
    /// A ring's track on the canvas. Never words.
    static let inkQuaternary = Color(uiColor: .quaternaryLabel)
    /// Quiet buttons, keys, and the track of a bar or ring.
    static let quietFill = Color(uiColor: .secondarySystemFill)
    /// Words and checks on any metric's fill but `muscleGroups`, in light and in dark.
    static let onMetric = Color.black
    /// Words on `Metric.muscleGroups`. It turns over in dark, where the indigo is lighter.
    static let onMuscle = Color(uiColor: .systemBackground)
    /// A muscle or a week under its band.
    static let muscleSoft = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.22, green: 0.243, blue: 0.427, alpha: 1)
            : UIColor(red: 0.784, green: 0.769, blue: 0.988, alpha: 1)
    })
    /// The hairline round the foot card and anything that floats, which sets it apart in dark.
    static let hairline = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.14) : UIColor(white: 0, alpha: 0.1)
    })
    fileprivate static let shade = Color(uiColor: UIColor { traits in
        UIColor(white: 0, alpha: traits.userInterfaceStyle == .dark ? 0.6 : 0.07)
    })
}

extension ShapeStyle where Self == Color {
    static var inkPrimary: Color { Color.inkPrimary }
    static var inkSecondary: Color { Color.inkSecondary }
    static var inkTertiary: Color { Color.inkTertiary }
    static var inkQuaternary: Color { Color.inkQuaternary }
    static var quietFill: Color { Color.quietFill }
    static var onMetric: Color { Color.onMetric }
    static var onMuscle: Color { Color.onMuscle }
    static var muscleSoft: Color { Color.muscleSoft }
}

// MARK: - Sizes

/// Sizes that are the plates style's own. Spacing is `Spacing`, and a plate's corners are `Radius.xl`.
enum PlateMetrics {
    // Spacing
    static let padding: CGFloat = 14
    static let gap: CGFloat = Spacing.s
    static let footPadding: CGFloat = 20

    // Corners
    static let keyRadius: CGFloat = 18
    static let footRadius: CGFloat = 32
    /// Round the button in the foot card once it has folded beside the tab.
    static let foldedInset: CGFloat = 2
    /// More than the tab bar's accessory lifts the foot card, and less than a keyboard does.
    static let accessoryReach: CGFloat = 100
    /// More than the tab bar and its accessory cover at the screen's foot, and less than a keyboard does.
    static let leastKeyboard: CGFloat = 200
    /// About what the accessory lifts it. The card goes this far first, and the rest once it is there.
    static let accessoryLift: CGFloat = 56
    /// What a page should have to scroll while the foot card is folded, so that a scroll brings the tab
    /// bar back. One with less keeps some of the whole card's room, and at most all of it.
    static let unfoldingScroll: CGFloat = 120

    // Controls
    static let target: CGFloat = 44
    static let action: CGFloat = 48
    static let actionStage: CGFloat = 52
    static let actionWide: CGFloat = 56
    static let key: CGFloat = 52
    static let check: CGFloat = 28
    static let stepCircle: CGFloat = 32

    // Plates
    static let height: CGFloat = 112
    static let chartHeight: CGFloat = 196
    /// The narrowest a plate goes before the grid puts fewer across.
    static let narrowest: CGFloat = 220

    // Lines
    static let dash: CGFloat = 2
    static let dashPattern: [CGFloat] = [6, 5]
    static let ring: CGFloat = 2

    // Charts
    static let bar: CGFloat = 8
    static let macroBar: CGFloat = 6
    static let line: CGFloat = 4
    static let dayRing: CGFloat = 40
    static let dayStroke: CGFloat = 4
    static let ringStroke: CGFloat = 12
    static let ringSize: CGFloat = 92

    /// How faint something is when it is left out.
    static let leftOut: Double = 0.45
}

// MARK: - Shadows

extension View {
    /// Something lifted off the page: a hairline and a soft shadow.
    func floating<S: InsettableShape>(in shape: S) -> some View {
        background {
            shape
                .fill(Color.surface)
                .shadow(color: .shade, radius: 12, y: 6)
                .overlay { shape.strokeBorder(Color.hairline, lineWidth: 0.5) }
        }
    }
}

/// The card at a screen's foot: round on top, and running on past the screen's edges, behind the tab
/// bar and the keyboard.
struct FootSurface: View {
    private var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: PlateMetrics.footRadius,
            topTrailingRadius: PlateMetrics.footRadius,
            style: .continuous
        )
    }

    var body: some View {
        shape
            .fill(Color.surface)
            .overlay { shape.stroke(Color.hairline, lineWidth: 0.5) }
            .shadow(color: .shade, radius: 14, y: -6)
            .ignoresSafeArea(edges: [.horizontal, .bottom])
    }
}

/// The same card on a screen with the tab bar under it, where it can fold into a capsule beside the collapsed tab.
/// `reach` is how far it runs on below, behind the tab bar.
struct FoldingFootSurface: View {
    let isFolded: Bool
    let reach: CGFloat

    private var shape: UnevenRoundedRectangle {
        let bottom: CGFloat = isFolded ? PlateMetrics.footRadius : 0
        return UnevenRoundedRectangle(
            topLeadingRadius: PlateMetrics.footRadius,
            bottomLeadingRadius: bottom,
            bottomTrailingRadius: bottom,
            topTrailingRadius: PlateMetrics.footRadius,
            style: .continuous
        )
    }

    var body: some View {
        shape
            .fill(.regularMaterial)
            .overlay { shape.fill(Color.surface.opacity(isFolded ? 0.7 : 1)) }
            .overlay { shape.stroke(Color.hairline, lineWidth: 0.5) }
            .shadow(color: .shade, radius: 14, y: isFolded ? 6 : -6)
            .ignoresSafeArea(edges: .horizontal)
            .padding(.bottom, isFolded ? 0 : -reach)
    }
}
