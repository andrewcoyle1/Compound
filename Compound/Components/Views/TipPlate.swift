//
//  TipPlate.swift
//  Compound
//
//  A tip over the button it is about: a card in the accent, with an arrow at its foot.
//

import SwiftUI
import TipKit

/// Where the button is that a tip stands over.
enum TipTarget {
    case middle
    /// The right one of two equal buttons.
    case trailingHalf
    /// The smaller button at the end of a stage.
    case trailingButton

    /// How far along the card the arrow is, 0 to 1.
    fileprivate var along: CGFloat {
        switch self {
        case .middle: 0.5
        case .trailingHalf: 0.75
        case .trailingButton: 0.78
        }
    }
}

struct TipPlate<Content: Tip>: View {
    let tip: Content
    var pointsAt = TipTarget.middle
    var onAction: () -> Void = { }

    var body: some View {
        TipView(tip) { _ in onAction() }
            .tipViewStyle(PlateTipStyle(target: pointsAt))
            // TipKit's own card would show under ours, and its corners would cut the arrow.
            .tipBackground(.clear)
            .tipCornerRadius(0)
    }
}

private struct PlateTipStyle: TipViewStyle {
    let target: TipTarget

    func makeBody(configuration: Configuration) -> some View {
        PlateTipBody(configuration: configuration, target: target)
    }
}

private struct PlateTipBody: View {
    let configuration: TipViewStyleConfiguration
    let target: TipTarget

    private enum Metrics {
        static let radius: CGFloat = 26
        static let arrow: CGFloat = 20
        static let arrowRadius: CGFloat = 4
        /// How far the arrow comes out of the card. TipKit cuts off what is drawn outside the tip, so the tip has room for it.
        static let reach: CGFloat = 10
    }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.m) {
            // The largest words need its room.
            if let image = configuration.image, !dynamicTypeSize.isAccessibilitySize {
                image.plateFont(.title).accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                configuration.title?.plateFont(.plateTitle).accessibilityAddTraits(.isHeader)
                configuration.message?.plateFont(.detail).opacity(0.8)
                ForEach(configuration.actions) { action in
                    Button(action: action.handler) {
                        action.label().plateFont(.action).padding(.horizontal, Spacing.l).padding(.vertical, Spacing.xs).frame(minHeight: PlateMetrics.target)
                            .background(Color.onAccent.opacity(0.18), in: .capsule)
                    }
                    .buttonStyle(.platePress)
                    .padding(.top, Spacing.s)
                }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                configuration.tip.invalidate(reason: .tipClosed)
            } label: {
                Image(systemName: Symbol.close)
                    .plateFont(.action)
                    .frame(width: PlateMetrics.target, height: PlateMetrics.target)
                    .contentShape(.rect)
            }
            .buttonStyle(.platePress)
            .accessibilityLabel("Close")
            // The cross grows with the words, and would reach the card's corner.
            .padding(.top, dynamicTypeSize.isAccessibilitySize ? -Spacing.xs : -Spacing.m)
            .padding(.trailing, dynamicTypeSize.isAccessibilitySize ? Spacing.s : 0)
        }
        .padding(.leading, Spacing.l)
        .padding(.vertical, PlateMetrics.padding)
        .foregroundStyle(.onAccent)
        .background {
            RoundedRectangle(cornerRadius: Metrics.radius, style: .continuous)
                .fill(.tint)
                .overlay { arrow }
        }
        .padding(.bottom, Metrics.reach)
    }

    /// The buttons stack at the largest text sizes, so there is no one button under it.
    @ViewBuilder private var arrow: some View {
        if !dynamicTypeSize.isAccessibilitySize {
            GeometryReader { proxy in
                RoundedRectangle(cornerRadius: Metrics.arrowRadius, style: .continuous)
                    .fill(.tint)
                    .frame(width: Metrics.arrow, height: Metrics.arrow)
                    .rotationEffect(.degrees(45))
                    .position(x: proxy.size.width * target.along, y: proxy.size.height - Metrics.arrow / 5)
            }
        }
    }
}

#Preview {
    TipPlate(tip: LighterDayTip(), pointsAt: .trailingButton)
        .padding()
        .background(Color.canvas)
        .task { AppTips.startForScreenshots(showing: .lighterDay) }
}
