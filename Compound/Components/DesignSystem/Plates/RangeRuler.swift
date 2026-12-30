//
//  RangeRuler.swift
//  Compound
//

import SwiftUI

/// A range set by its two ends, on a ruler that stays put: the fewest and most reps of a set. Drag
/// either end, or tap a mark to bring the nearer one to it. Dragging one end past the other pushes it.
struct RangeRuler: View {
    let title: String
    let lowTitle: String
    let highTitle: String
    @Binding var range: ClosedRange<Int>
    let bounds: ClosedRange<Int>

    private enum End { case low, high }
    @State private var held: End?

    private static let height: CGFloat = 60
    private static let track: CGFloat = 40
    private static let handle: CGFloat = 6

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            ZStack(alignment: .topLeading) {
                marks
                RoundedRectangle(cornerRadius: Radius.s, style: .continuous)
                    .fill(Color.doneArea)
                    .frame(width: max(0, x(range.upperBound, width) - x(range.lowerBound, width)) + Self.handle, height: Self.track)
                    .offset(x: x(range.lowerBound, width) - Self.handle / 2)
                handle(at: range.lowerBound, width: width, title: lowTitle, end: .low)
                handle(at: range.upperBound, width: width, title: highTitle, end: .high)
            }
            .contentShape(.rect)
            .gesture(drag(width))
        }
        .frame(height: Self.height)
        .sensoryFeedback(.selection, trigger: range)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: title))
    }

    private var span: CGFloat { CGFloat(bounds.upperBound - bounds.lowerBound) }

    /// Half a handle in from either edge, so that an end at the edge is whole.
    private func x(_ value: Int, _ width: CGFloat) -> CGFloat {
        let inset = Spacing.s
        return inset + (width - 2 * inset) * CGFloat(value - bounds.lowerBound) / span
    }

    private func value(at place: CGFloat, _ width: CGFloat) -> Int {
        let inset = Spacing.s
        let part = min(max((place - inset) / max(width - 2 * inset, 1), 0), 1)
        return bounds.lowerBound + Int((part * span).rounded())
    }

    private func drag(_ width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { drag in
                let value = value(at: drag.location.x, width)
                let end = held ?? nearest(to: self.value(at: drag.startLocation.x, width))
                held = end
                set(end, to: value)
            }
            .onEnded { _ in held = nil }
    }

    /// Between two ends in one place, the side of them that was touched says which.
    private func nearest(to value: Int) -> End {
        let low = abs(value - range.lowerBound), high = abs(value - range.upperBound)
        if low == high { return value > range.upperBound ? .high : .low }
        return low < high ? .low : .high
    }

    private func set(_ end: End, to value: Int) {
        let value = min(max(value, bounds.lowerBound), bounds.upperBound)
        let new = switch end {
        case .low: value...max(value, range.upperBound)
        case .high: min(value, range.lowerBound)...value
        }
        if new != range { range = new }
    }

    private func handle(at value: Int, width: CGFloat, title: String, end: End) -> some View {
        Capsule()
            .fill(.tint)
            .frame(width: Self.handle, height: Self.track)
            .offset(x: x(value, width) - Self.handle / 2)
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: title))
            .accessibilityValue(Text(verbatim: value.formatted()))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: set(end, to: value + 1)
                case .decrement: set(end, to: value - 1)
                @unknown default: break
                }
            }
    }

    private var marks: some View {
        Canvas { context, size in
            for value in bounds {
                let isNumbered = value == bounds.lowerBound || value.isMultiple(of: 5)
                let height: CGFloat = isNumbered ? 26 : 16
                let middle = x(value, size.width)
                let tick = CGRect(x: middle - 1, y: (Self.track - height) / 2, width: 2, height: height)
                context.fill(Path(roundedRect: tick, cornerRadius: 1), with: .color(.inkTertiary))
                guard isNumbered else { continue }
                let number = Text(verbatim: value.formatted())
                    .font(.system(.footnote, design: .rounded, weight: .medium))
                    .foregroundStyle(.inkSecondary)
                context.draw(number, at: CGPoint(x: middle, y: size.height), anchor: .bottom)
            }
        }
        // The numbers have the room between two marks and no more.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

#Preview {
    @Previewable @State var range = 8...12
    RangeRuler(title: "Reps", lowTitle: "Fewest reps", highTitle: "Most reps", range: $range, bounds: 1...20)
        .padding()
        .background(Color.canvas)
}
