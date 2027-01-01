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

/// Stops next to one another that share a circle until one of them is picked.
struct RibbonStack: Equatable {
    let stopIds: [String]
    let symbol: String
    /// "2 meals".
    let caption: String
    /// What VoiceOver says it is.
    let spoken: String
}

/// A day, or a story, as circles on a line: soft orange for what is done, with a black dot at now. One is
/// picked at a time, and its black ring slides to it. Tapping a stack picks the last stop in it, which fans it
/// out where it is while the other circles shrink; picking one of those folds it again.
struct Ribbon: View {
    let stops: [RibbonStop]
    /// How many are behind now. The line is solid up to there and dotted after.
    let behind: Int
    var stacks: [RibbonStack] = []
    var showsNow = true
    @Binding var selection: String

    @Namespace private var circles
    @State private var width: CGFloat = 0

    private enum Metrics {
        static let circle: CGFloat = PlateMetrics.dayRing
        static let ring: CGFloat = 2.5
        static let gap: CGFloat = 3
        static let line: CGFloat = 3
        static let now: CGFloat = 10
        /// The size of the others while a stack is open.
        static let aside: CGFloat = 0.74
        /// A stack shows the edges of this many circles behind its first, each so far to the side and so much smaller.
        static let edges = 2
        /// The line that stays in sight between the circles of an open stack, and the room for the ring.
        static let apart: CGFloat = 16
        static let edge: CGFloat = 7
        static let edgeShrink: CGFloat = 0.08
        static let edgeGap: CGFloat = 2
    }

    var body: some View {
        let cells = cells
        RibbonLayout {
            ForEach(cells) { cell in
                button(cell)
                    .frame(maxWidth: .infinity)
                    .background(alignment: .top) { line(cell) }
                    .overlay(alignment: .topLeading) {
                        if showsNow, cell.index == behind, cell.index > 0 { nowDot(size: Metrics.now * cell.crowding) }
                    }
                    .layoutValue(key: RibbonSpan.self, value: cell.span)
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
        .reducedMotionAnimation(.standard, value: stacks)
        .reducedMotionAnimation(.standard, value: behind)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .padding(.top, Metrics.ring + Metrics.gap)
        // The circles can't grow, so their captions stop before they run into one another.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .sensoryFeedback(.selection, trigger: selection)
    }

    // MARK: - Where each circle goes

    private struct Cell: Identifiable {
        let stop: RibbonStop
        /// Its place among the stops.
        let index: Int
        /// The closed stack it is in, and how many of that are in front of it.
        var stack: RibbonStack?
        var inFront = 0
        /// Another stack is open.
        var isAside = false
        /// Its share of the width. Everything in a closed stack has the same one.
        var span = Span(start: 0, length: 1)
        /// Less than 1 when an open stack has more circles than fit at full size.
        var crowding: CGFloat = 1
        var isFirst = false
        var isLast = false

        var id: String { stop.id }
        var isHidden: Bool { stack != nil && inFront > 0 }
    }

    private var cells: [Cell] {
        /// The stops in groups: a stack's together, and each other one by itself.
        let groups = stops.indices.reduce(into: [[Int]]()) { groups, index in
            if let last = groups.last?.last, let stack = stack(with: stops[index].id), stack.stopIds.contains(stops[last].id) {
                groups[groups.count - 1].append(index)
            } else {
                groups.append([index])
            }
        }
        let open = groups.firstIndex { $0.count > 1 && $0.contains { stops[$0].id == selection } }
        let share = { (group: Int) -> CGFloat in
            guard let open else { return 1 }
            return group == open ? CGFloat(groups[group].count) : Metrics.aside
        }
        let total = groups.indices.reduce(0) { $0 + share($1) }
        let isMeasured = open != nil && width > 0
        let crowding = isMeasured ? min(1, width / total / (Metrics.circle + Metrics.apart)) : 1

        var cells: [Cell] = []
        var start: CGFloat = 0
        for (place, group) in groups.enumerated() {
            let length = share(place) / total
            let isClosed = group.count > 1 && place != open
            for (order, index) in group.enumerated() {
                let each = length / CGFloat(group.count)
                cells.append(Cell(
                    stop: stops[index],
                    index: index,
                    stack: isClosed ? stack(with: stops[index].id) : nil,
                    inFront: isClosed ? group.count - 1 - order : 0,
                    isAside: open != nil && place != open,
                    span: isClosed ? Span(start: start, length: length) : Span(start: start + each * CGFloat(order), length: each),
                    crowding: crowding,
                    isFirst: isClosed ? place == 0 : index == 0,
                    isLast: isClosed ? place == groups.count - 1 : index == stops.count - 1
                ))
            }
            start += length
        }
        return cells
    }

    private func stack(with id: String) -> RibbonStack? {
        stacks.first { $0.stopIds.count > 1 && $0.stopIds.contains(id) }
    }

    // MARK: - Drawn

    private func button(_ cell: Cell) -> some View {
        let stop = cell.stop
        let isPicked = stop.id == selection
        let caption = cell.stack?.caption ?? stop.caption
        return Button {
            selection = stop.id
        } label: {
            VStack(spacing: Spacing.s) {
                sized(cell)
                Text(verbatim: caption)
                    .plateFont(.noteStrong)
                    .monospacedDigit()
                    .foregroundStyle(isPicked ? .inkPrimary : .inkSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, Spacing.xxs)
                    .opacity(cell.isAside || cell.isHidden ? 0 : 1)
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .allowsHitTesting(!cell.isHidden)
        .accessibilityHidden(cell.isHidden)
        .accessibilityLabel(Text(verbatim: cell.stack?.spoken ?? stop.spoken))
        .accessibilityValue(stop.isDone ? Text("Done") : Text("Not done"))
        .accessibilityHint(cell.stack == nil ? Text(verbatim: "") : Text("Shows each one"))
        .accessibilityAddTraits(isPicked ? .isSelected : [])
        .accessibilityShowsLargeContentViewer {
            Label { Text(verbatim: caption) } icon: { Image(systemName: cell.stack?.symbol ?? stop.symbol) }
        }
    }

    /// The circle at its size. Behind the first of a closed stack, each shows an edge to its side.
    private func sized(_ cell: Cell) -> some View {
        let depth = CGFloat(min(cell.inFront, Metrics.edges))
        let scale = (cell.isAside ? Metrics.aside : 1) * cell.crowding * (1 - Metrics.edgeShrink * depth)
        // A stack leans to the side its edges are on, so it moves over to stay in the middle.
        let lean = cell.stack == nil ? 0 : Metrics.gap - Metrics.edge * depth
        return mark(cell)
            .scaleEffect(scale)
            .frame(width: Metrics.circle * scale, height: Metrics.circle * scale)
            .matchedGeometryEffect(id: cell.id, in: circles)
            .frame(height: Metrics.circle)
            .offset(x: lean)
            .opacity(cell.inFront > Metrics.edges ? 0 : 1)
    }

    private func mark(_ cell: Cell) -> some View {
        let stop = cell.stop
        return ZStack {
            // Clears the line around the circle.
            Circle().fill(Color.surface).padding(cell.stack == nil ? -Metrics.gap - 1 : -Metrics.edgeGap)
            Circle().strokeBorder(.inkTertiary, lineWidth: PlateMetrics.ring)
            Circle()
                .inset(by: PlateMetrics.ring / 2)
                .trim(from: 0, to: stop.fraction)
                .stroke(.tint, style: StrokeStyle(lineWidth: PlateMetrics.ring, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .opacity(stop.fraction > 0 ? 1 : 0)
            // Fills from the middle once it is done.
            Circle().fill(Color.doneMark).scaleEffect(stop.isDone ? 1 : 0.01).opacity(stop.isDone ? 1 : 0)
            Image(systemName: cell.stack?.symbol ?? stop.symbol)
                .plateFont(.action)
                .foregroundStyle(stop.isDone ? Color.onMetric : .inkPrimary)
                .flickers(stop.isDone)
                .opacity(cell.isHidden ? 0 : 1)
        }
        .frame(width: Metrics.circle, height: Metrics.circle)
        .reducedMotionAnimation(.standard, value: stop.isDone)
        .reducedMotionAnimation(.grow, value: stop.fraction)
    }

    /// The line through a circle: solid up to now, dotted after it, and none past either end.
    private func line(_ cell: Cell) -> some View {
        let isBehind = cell.index < behind
        let style = StrokeStyle(lineWidth: Metrics.line, lineCap: .round, dash: isBehind ? [] : [0.1, Spacing.s])
        let ink: Color = isBehind ? .accentColor : .inkTertiary
        // In a closed stack only the one at the back draws it, or it would cross those behind it.
        let isCovered = cell.stack.map { $0.stopIds.first != cell.id } ?? false
        return HStack(spacing: 0) {
            HorizontalLine().stroke(cell.isFirst ? .clear : ink, style: style)
            HorizontalLine().stroke(cell.isLast ? .clear : ink, style: style)
        }
        .frame(height: Metrics.circle)
        .opacity(isCovered ? 0 : 1)
        .accessibilityHidden(true)
    }

    private func nowDot(size: CGFloat) -> some View {
        Circle()
            .fill(.tint)
            .frame(width: size, height: size)
            .offset(x: -size / 2, y: (Metrics.circle - size) / 2)
            .accessibilityHidden(true)
    }
}

// MARK: - Layout

/// A share of the ribbon's width, 0 to 1.
private struct Span: Equatable {
    let start: CGFloat
    let length: CGFloat
}

private struct RibbonSpan: LayoutValueKey {
    static let defaultValue = Span(start: 0, length: 1)
}

/// Gives each circle its own share of the width, so those of a closed stack can lie on one another and slide
/// apart when it opens.
private struct RibbonLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? CGFloat(subviews.count) * PlateMetrics.target
        let height = subviews.map { $0.sizeThatFits(ProposedViewSize(width: width * $0[RibbonSpan.self].length, height: nil)).height }.max()
        return CGSize(width: width, height: height ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for subview in subviews {
            let span = subview[RibbonSpan.self]
            subview.place(
                at: CGPoint(x: bounds.minX + bounds.width * span.start, y: bounds.minY),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: bounds.width * span.length, height: nil)
            )
        }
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

#Preview("A day") {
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

#Preview("A stack") {
    @Previewable @State var picked = "5"
    Ribbon(
        stops: [
            RibbonStop(id: "1", symbol: Symbol.meal, caption: "1:37 AM", spoken: "Snack", isDone: true),
            RibbonStop(id: "2", symbol: Symbol.scaleWeight, caption: "9:30", spoken: "Weigh-in", isDone: true),
            RibbonStop(id: "3", symbol: Symbol.meal, caption: "9:36", spoken: "Breakfast", isDone: true),
            RibbonStop(id: "4", symbol: Symbol.meal, caption: "1:52", spoken: "Lunch", isDone: true),
            RibbonStop(id: "5", symbol: Symbol.workout, caption: "Workout", spoken: "Workout"),
            RibbonStop(id: "6", symbol: Symbol.meal, caption: "Meal", spoken: "Meal"),
            RibbonStop(id: "7", symbol: Symbol.steps, caption: "Steps", spoken: "Steps", fraction: 0.6)
        ],
        behind: 4,
        stacks: [RibbonStack(stopIds: ["3", "4"], symbol: Symbol.meal, caption: "2 meals", spoken: "2 meals")],
        selection: $picked
    )
    .padding()
    .background(Color.surface)
}
