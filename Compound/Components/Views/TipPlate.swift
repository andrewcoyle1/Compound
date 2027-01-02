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
    }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.m) {
            if let image = configuration.image {
                image.plateFont(.title).accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                configuration.title?.plateFont(.plateTitle).accessibilityAddTraits(.isHeader)
                configuration.message?.plateFont(.detail).opacity(0.8)
                ForEach(configuration.actions) { action in
                    Button(action: action.handler) {
                        action.label().plateFont(.action).padding(.horizontal, Spacing.l).frame(minHeight: PlateMetrics.target)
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
            .padding(.top, -Spacing.m)
        }
        .padding(.leading, Spacing.l)
        .padding(.vertical, PlateMetrics.padding)
        .foregroundStyle(.onAccent)
        .background {
            RoundedRectangle(cornerRadius: Metrics.radius, style: .continuous)
                .fill(.tint)
                .overlay { arrow }
        }
        .padding(.bottom, Spacing.xs)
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
