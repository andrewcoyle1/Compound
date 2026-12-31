//
//  MarkLoader.swift
//  Compound
//
//  The mark at work, for the few long waits. A screen filling in keeps its `LoadingPlates`, and a button, a search
//  field and pull to refresh keep Apple's spinner.
//

import SwiftUI

/// Put words beside it that say what is happening: VoiceOver skips the drawing.
struct MarkLoader: View {
    enum Style {
        /// The plate and its middle turn opposite ways. For the coach, signing in, and anything else that isn't food.
        case turn
        /// The plate is eaten and comes back. For food being recognized.
        case eaten
    }

    enum Size: CGFloat {
        case small = 28
        case large = 72
    }

    var style: Style = .turn
    var size: Size = .small

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .body) private var textScale = 1.0
    @State private var start = Date.now

    var body: some View {
        TimelineView(.animation) { timeline in
            let time = timeline.date.timeIntervalSince(start)
            Canvas { context, canvas in
                let scale = canvas.width / MarkShape.bounds.width
                context.scaleBy(x: scale, y: scale)
                context.translateBy(x: -MarkShape.bounds.minX, y: -MarkShape.bounds.minY)
                context.drawMark(pose(at: time))
            }
            .opacity(reduceMotion ? 0.7 + 0.3 * cos(time * 2 * .pi / 1.8) : 1)
        }
        .frame(width: size.rawValue * textScale, height: size.rawValue * textScale)
        .accessibilityHidden(true)
    }

    private func pose(at time: Double) -> MarkPose {
        guard !reduceMotion else { return MarkPose() }
        return switch style {
        case .turn: .turning(at: max(time, 0))
        case .eaten: .eaten(at: max(time, 0))
        }
    }
}

/// Real progress: a pair of plates goes on the bar for each fifth done. Use it only where the parts are counted,
/// with the count in words beside it.
struct LoadBar: View {
    let done: Int
    let total: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let heights: [CGFloat] = [88, 88, 72, 56, 40]
    private static let plateWidth: CGFloat = 13
    private static let travel: CGFloat = 60

    /// How many pairs are on. The last goes on only when everything is done.
    static func pairs(done: Int, total: Int) -> Int {
        guard total > 0 else { return 0 }
        return min(max(done, 0), total) * heights.count / total
    }

    var body: some View {
        let pairs = Self.pairs(done: done, total: total)
        HStack(spacing: Spacing.xxs) {
            ForEach(Self.heights.indices.reversed(), id: \.self) { plate($0, pairs: pairs, side: -1) }
            Capsule()
                .fill(.inkSecondary)
                .frame(width: Spacing.xxl, height: PlateMetrics.bar)
            ForEach(Self.heights.indices, id: \.self) { plate($0, pairs: pairs, side: 1) }
        }
        .padding(.horizontal, Spacing.l)
        .background { Capsule().fill(.quietFill).frame(height: PlateMetrics.bar) }
        .frame(height: Self.heights[0])
        .reducedMotionAnimation(.plate, value: pairs)
        .accessibilityHidden(true)
    }

    private func plate(_ index: Int, pairs: Int, side: CGFloat) -> some View {
        let isOn = index < pairs
        return RoundedRectangle(cornerRadius: Radius.s, style: .continuous)
            .fill(.doneMark)
            .frame(width: Self.plateWidth, height: Self.heights[index])
            .opacity(isOn ? 1 : 0)
            .offset(x: isOn || reduceMotion ? 0 : side * Self.travel)
    }
}

private struct MarkLoaderPreview: View {
    var body: some View {
        VStack(spacing: Spacing.xl) {
            HStack(spacing: Spacing.xl) {
                MarkLoader()
                MarkLoader(size: .large)
                MarkLoader(style: .eaten)
                MarkLoader(style: .eaten, size: .large)
            }
            LoadBar(done: 0, total: 40)
            LoadBar(done: 25, total: 40)
            LoadBar(done: 40, total: 40)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.canvas)
    }
}

#Preview("Light") { MarkLoaderPreview().preferredColorScheme(.light) }
#Preview("Dark") { MarkLoaderPreview().preferredColorScheme(.dark) }
#Preview("Accessibility size") { MarkLoaderPreview().dynamicTypeSize(.accessibility3) }
