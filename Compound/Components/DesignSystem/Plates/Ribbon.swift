//
//  Ribbon.swift
//  Compound
//

import SwiftUI

/// One circle on a `Ribbon`.
struct RibbonStop: Identifiable, Equatable {
    let id: String
    let symbol: String
    /// The time it was logged, "~8:15" for when it usually is, or its name.
    let caption: String
    /// What VoiceOver says it is.
    let spoken: String
    var isDone = false
    /// How far along it is, 0 to 1, for something that lasts all day.
    var fraction: Double = 0
}

/// A day, or a story, as circles on a line: soft orange for what is done, with a black dot at now. One is
/// picked at a time, and its black ring slides to it.
struct Ribbon: View {
    let stops: [RibbonStop]
    /// How many are behind now. The line is solid up to there and dotted after.
    let behind: Int
    var showsNow = true
    @Binding var selection: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var circles

    private enum Metrics {
        static let circle: CGFloat = PlateMetrics.dayRing
        static let ring: CGFloat = 2.5
        static let gap: CGFloat = 3
        static let line: CGFloat = 3
        static let now: CGFloat = 10
    }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(stops.enumerated()), id: \.element.id) { index, stop in
                cell(stop)
                    .frame(maxWidth: .infinity)
                    .background(alignment: .top) { line(index) }
                    .overlay(alignment: .topLeading) {
                        if showsNow, index == behind, index > 0 { nowDot }
                    }
            }
        }
        // One ring, which slides to whichever is picked.
        .overlay {
            Circle()
                .strokeBorder(.tint, lineWidth: Metrics.ring)
                .padding(-Metrics.gap - Metrics.ring)
                .matchedGeometryEffect(id: selection, in: circles, isSource: false)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .reducedMotionAnimation(.plate, value: selection)
        // Something logged takes its place in the day, and the rest make room.
        .reducedMotionAnimation(.standard, value: stops.map(\.id))
        .reducedMotionAnimation(.standard, value: behind)
        .padding(.top, Metrics.ring + Metrics.gap)
        // The circles can't grow, so their captions stop before they run into one another.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .sensoryFeedback(.selection, trigger: selection)
    }

    private func cell(_ stop: RibbonStop) -> some View {
        let isPicked = stop.id == selection
        return Button {
            selection = stop.id
        } label: {
            VStack(spacing: Spacing.s) {
                mark(stop)
                    .matchedGeometryEffect(id: stop.id, in: circles)
                Text(verbatim: stop.caption)
                    .plateFont(.noteStrong)
                    .monospacedDigit()
                    .foregroundStyle(isPicked ? .inkPrimary : .inkSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, Spacing.xxs)
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: stop.spoken))
        .accessibilityValue(stop.isDone ? Text("Done") : Text("Not done"))
        .accessibilityAddTraits(isPicked ? .isSelected : [])
        .accessibilityShowsLargeContentViewer {
            Label { Text(verbatim: stop.caption) } icon: { Image(systemName: stop.symbol) }
        }
    }

    private func mark(_ stop: RibbonStop) -> some View {
        ZStack {
            // Clears the line around the circle.
            Circle().fill(Color.surface).padding(-Metrics.gap - 1)
            Circle().strokeBorder(.inkTertiary, lineWidth: PlateMetrics.ring)
            Circle()
                .inset(by: PlateMetrics.ring / 2)
                .trim(from: 0, to: stop.fraction)
                .stroke(.tint, style: StrokeStyle(lineWidth: PlateMetrics.ring, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .opacity(stop.fraction > 0 ? 1 : 0)
            // Fills from the middle once it is done.
            Circle().fill(Color.doneMark).scaleEffect(stop.isDone ? 1 : 0.01).opacity(stop.isDone ? 1 : 0)
            Image(systemName: stop.symbol)
                .plateFont(.action)
                .foregroundStyle(stop.isDone ? Color.onMetric : .inkPrimary)
                .flickers(stop.isDone)
        }
        .frame(width: Metrics.circle, height: Metrics.circle)
        .reducedMotionAnimation(.standard, value: stop.isDone)
        .reducedMotionAnimation(.grow, value: stop.fraction)
    }

    /// The line through a circle: solid up to now, dotted after it, and none past either end.
    private func line(_ index: Int) -> some View {
        let isBehind = index < behind
        let style = StrokeStyle(lineWidth: Metrics.line, lineCap: .round, dash: isBehind ? [] : [0.1, Spacing.s])
        let ink: Color = isBehind ? .accentColor : .inkTertiary
        return HStack(spacing: 0) {
            HorizontalLine().stroke(index == 0 ? .clear : ink, style: style)
            HorizontalLine().stroke(index == stops.count - 1 ? .clear : ink, style: style)
        }
        .frame(height: Metrics.circle)
        .accessibilityHidden(true)
    }

    private var nowDot: some View {
        Circle()
            .fill(.tint)
            .frame(width: Metrics.now, height: Metrics.now)
            .offset(x: -Metrics.now / 2, y: (Metrics.circle - Metrics.now) / 2)
            .accessibilityHidden(true)
    }
}

private struct HorizontalLine: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        }
    }
}

#Preview {
    @Previewable @State var picked = "3"
    Ribbon(
        stops: [
            RibbonStop(id: "1", symbol: Symbol.scaleWeight, caption: "7:02", spoken: "Weigh-in", isDone: true),
            RibbonStop(id: "2", symbol: Symbol.meal, caption: "7:15", spoken: "Breakfast", isDone: true),
            RibbonStop(id: "3", symbol: Symbol.workout, caption: "~5:30", spoken: "Workout"),
            RibbonStop(id: "4", symbol: Symbol.meal, caption: "~7:30", spoken: "Dinner"),
            RibbonStop(id: "5", symbol: Symbol.steps, caption: "Steps", spoken: "Steps", fraction: 0.6)
        ],
        behind: 2,
        selection: $picked
    )
    .padding()
    .background(Color.surface)
}
