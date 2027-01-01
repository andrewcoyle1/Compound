//
//  PlateButtons.swift
//  Compound
//

import SwiftUI

extension DynamicTypeSize {
    /// A plate button's outline. At the accessibility sizes its words take several lines, and a tall
    /// capsule's ends would cut into the first and the last, so the corners stay a plate's.
    var plateButtonShape: AnyShape {
        isAccessibilitySize ? AnyShape(.rect(cornerRadius: Radius.xl, style: .continuous)) : AnyShape(.capsule)
    }
}

/// The one orange button: what this screen is for. One on a screen.
///
///     Button("Start", systemImage: Symbol.start, action: start).buttonStyle(.platePrimary)
struct PlatePrimaryStyle: ButtonStyle {
    var height: CGFloat = PlateMetrics.action
    /// As wide as it is let, for a form's foot or a stage.
    var isWide = false

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.foldedFootHeight) private var foldedHeight
    @Environment(\.footButtonFills) private var fillsFoot

    func makeBody(configuration: Configuration) -> some View {
        PlateButtonBody(configuration: configuration) {
            configuration.label
                .plateFont(.action)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 1)
                .minimumScaleFactor(0.7)
                .multilineTextAlignment(.center)
                .foregroundStyle(isEnabled ? Color.onAction : .inkSecondary)
                // Beside a folded figure, which needs the room more.
                .padding(.horizontal, foldedHeight != nil && !fillsFoot ? Spacing.m : Spacing.xl)
                .padding(.vertical, dynamicTypeSize.isAccessibilitySize ? Spacing.s : 0)
                .frame(maxWidth: isWide || foldedHeight != nil && fillsFoot ? .infinity : nil, minHeight: foldedHeight ?? height)
                // Gray while it can't be pressed: faded orange loses its black words in the dark.
                .background(isEnabled ? Color.action : .quietFill, in: dynamicTypeSize.plateButtonShape)
        }
    }
}

/// Everything beside the main action: gray, with a label. A deleting one has its label in red.
struct PlateQuietStyle: ButtonStyle {
    var height: CGFloat = PlateMetrics.action
    var isWide = false

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.foldedFootHeight) private var foldedHeight
    @Environment(\.footButtonFills) private var fillsFoot

    func makeBody(configuration: Configuration) -> some View {
        PlateButtonBody(configuration: configuration) {
            configuration.label
                .plateFont(.action)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                .minimumScaleFactor(0.7)
                .multilineTextAlignment(.center)
                .foregroundStyle(configuration.role == .destructive ? Color.danger : .inkPrimary)
                // Beside a folded figure, which needs the room more.
                .padding(.horizontal, foldedHeight != nil && !fillsFoot ? Spacing.m : Spacing.xl)
                .padding(.vertical, dynamicTypeSize.isAccessibilitySize ? Spacing.s : 0)
                .frame(maxWidth: isWide || foldedHeight != nil && fillsFoot ? .infinity : nil, minHeight: foldedHeight ?? height)
                .background(.quietFill, in: dynamicTypeSize.plateButtonShape)
                .opacity(isEnabled ? 1 : PlateMetrics.leftOut)
        }
    }
}

/// The main button once it has been pressed and stays that way, such as a cheer: soft orange. Give it a check.
struct PlateDoneStyle: ButtonStyle {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.foldedFootHeight) private var foldedHeight

    func makeBody(configuration: Configuration) -> some View {
        PlateButtonBody(configuration: configuration) {
            configuration.label
                .plateFont(.action)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                .minimumScaleFactor(0.7)
                .multilineTextAlignment(.center)
                .foregroundStyle(.inkPrimary)
                .padding(.horizontal, Spacing.xl)
                .padding(.vertical, dynamicTypeSize.isAccessibilitySize ? Spacing.s : 0)
                .frame(maxWidth: .infinity, minHeight: foldedHeight ?? PlateMetrics.actionWide)
                .background(.doneArea, in: dynamicTypeSize.plateButtonShape)
        }
    }
}

/// A round one, with a symbol only: gray on a card, white on the canvas, orange where it is the main one, and
/// black while what it opens is open.
struct PlateRoundStyle: ButtonStyle {
    var size: CGFloat = PlateMetrics.action
    var isOnCanvas = false
    var isMain = false
    var isPicked = false

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.foldedFootHeight) private var foldedHeight

    func makeBody(configuration: Configuration) -> some View {
        let size = min(size, foldedHeight ?? size)
        return PlateButtonBody(configuration: configuration) {
            configuration.label
                .labelStyle(.iconOnly)
                .plateFont(.action)
                .foregroundStyle(isPicked ? Color.onAccent : isMain && isEnabled ? .onAction : .inkPrimary)
                .frame(width: size, height: size)
                .background(isPicked ? Color.accentColor : isMain && isEnabled ? .action : isOnCanvas ? .surface : .quietFill, in: .circle)
                .opacity(isEnabled ? 1 : PlateMetrics.leftOut)
        }
        // The circle can't grow in the foot, so holding it shows it large.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityShowsLargeContentViewer { configuration.label }
    }
}

private struct PlateButtonBody<Content: View>: View {
    let configuration: ButtonStyleConfiguration
    @ViewBuilder let content: Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        content
            .contentShape(dynamicTypeSize.plateButtonShape)
            .scaleEffect(configuration.isPressed && !reduceMotion ? PlateTiming.pressedScale : 1)
            .opacity(configuration.isPressed && reduceMotion ? 0.6 : 1)
            .reducedMotionAnimation(.press, value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PlatePrimaryStyle {
    /// In the foot, beside a figure.
    static var platePrimary: PlatePrimaryStyle { PlatePrimaryStyle() }
    /// On a stage, taking the room its neighbors leave.
    static var platePrimaryStage: PlatePrimaryStyle { PlatePrimaryStyle(height: PlateMetrics.actionStage, isWide: true) }
    /// Across the foot of a form.
    static var platePrimaryWide: PlatePrimaryStyle { PlatePrimaryStyle(height: PlateMetrics.actionWide, isWide: true) }
}

extension ButtonStyle where Self == PlateQuietStyle {
    static var plateQuiet: PlateQuietStyle { PlateQuietStyle() }
    static var plateQuietStage: PlateQuietStyle { PlateQuietStyle(height: PlateMetrics.actionStage) }
    static var plateQuietWide: PlateQuietStyle { PlateQuietStyle(height: PlateMetrics.actionWide, isWide: true) }
}

extension ButtonStyle where Self == PlateRoundStyle {
    static var plateRound: PlateRoundStyle { PlateRoundStyle() }
    static var plateRoundOnCanvas: PlateRoundStyle { PlateRoundStyle(size: PlateMetrics.target, isOnCanvas: true) }
}

extension ButtonStyle where Self == PlateDoneStyle {
    static var plateDoneWide: PlateDoneStyle { PlateDoneStyle() }
}

/// A few ranges or units side by side; the picked one is black. Two to five short options.
struct SegmentPills<Option: Hashable>: View {
    let options: [Option]
    @Binding var selection: Option
    let title: (Option) -> String

    @Namespace private var pills
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(spacing: Spacing.xs) {
            ForEach(options, id: \.self) { option in
                let isPicked = option == selection
                Button { selection = option } label: {
                    Text(verbatim: title(option))
                        .plateFont(.detailStrong)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                        .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 0.5 : 0.7)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(isPicked ? Color.onAccent : .inkPrimary)
                        .padding(.vertical, dynamicTypeSize.isAccessibilitySize ? Spacing.s : 0)
                        .padding(.horizontal, dynamicTypeSize.isAccessibilitySize ? Spacing.xs : Spacing.s)
                        .frame(maxWidth: .infinity, minHeight: PlateMetrics.target)
                        .background {
                            if isPicked {
                                dynamicTypeSize.plateButtonShape.fill(.tint).matchedGeometryEffect(id: "picked", in: pills)
                            }
                        }
                        .contentShape(dynamicTypeSize.plateButtonShape)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isPicked ? .isSelected : [])
            }
        }
        .background(Color.surface, in: dynamicTypeSize.plateButtonShape)
        .reducedMotionAnimation(.plate, value: selection)
        .sensoryFeedback(.selection, trigger: selection)
    }
}

/// White on the canvas, over or beside the orange button.
struct PlateCanvasStyle: ButtonStyle {
    var height: CGFloat = PlateMetrics.actionStage

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.foldedFootHeight) private var foldedHeight

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .plateFont(.action)
            // An exercise's name can be in it, so at the accessibility sizes it takes the lines it needs.
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
            .minimumScaleFactor(0.7)
            .multilineTextAlignment(.center)
            .foregroundStyle(configuration.role == .destructive ? Color.danger : .inkPrimary)
            .padding(.horizontal, Spacing.m)
            .padding(.vertical, dynamicTypeSize.isAccessibilitySize ? Spacing.s : 0)
            .frame(maxWidth: .infinity, minHeight: foldedHeight ?? height)
            .background(Color.surface, in: dynamicTypeSize.plateButtonShape)
            .contentShape(dynamicTypeSize.plateButtonShape)
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// Two buttons side by side, or one over the other at the accessibility sizes, where half the width
/// breaks their words.
struct PlateButtonPair<Buttons: View>: View {
    var spacing: CGFloat = Spacing.s
    @ViewBuilder let buttons: Buttons

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: spacing))
            : AnyLayout(HStackLayout(spacing: spacing))
        layout { buttons }
    }
}

/// One of a few, picked or not: black when it is.
struct PickStyle: ButtonStyle {
    let isPicked: Bool
    var isWide = false
    var isOnCanvas = true

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .plateFont(.detailStrong)
            .plateLines(1)
            .minimumScaleFactor(0.7)
            .multilineTextAlignment(.center)
            .foregroundStyle(isPicked ? Color.onAccent : .inkPrimary)
            .padding(.horizontal, Spacing.m)
            .padding(.vertical, dynamicTypeSize.isAccessibilitySize ? Spacing.xs : 0)
            .frame(maxWidth: isWide ? .infinity : nil, minHeight: PlateMetrics.target)
            .background(isPicked ? Color.accentColor : isOnCanvas ? .surface : .quietFill, in: dynamicTypeSize.plateButtonShape)
            .contentShape(dynamicTypeSize.plateButtonShape)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .accessibilityAddTraits(isPicked ? .isSelected : [])
    }
}
