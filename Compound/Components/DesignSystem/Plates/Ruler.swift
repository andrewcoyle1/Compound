//
//  Ruler.swift
//  Compound
//

import SwiftUI

/// A ruler that slides under a fixed mark: how amounts are set. It starts on the last value, clicks into
/// each step with a light tap, and a flick carries on and settles on a step. The figure above it is the
/// screen's own, and tapping that opens a `Keypad`.
///
/// It scrolls as any scroll view does, and only the marks in sight are drawn, so a range of thousands
/// costs no more than one of ten.
struct Ruler: View {
    let title: String
    @Binding var value: Double
    let scale: RulerScale
    /// Last time's value, as an orange dot over its mark.
    var lastTime: Double?
    /// A value that meets the day's protein, as a dot of its color.
    var protein: Double?
    /// The values aimed for, shaded.
    var aim: ClosedRange<Double>?
    /// How far apart the marks are.
    let gap: CGFloat
    /// What a number under a mark reads, where it isn't the number itself: "1:50", "body".
    var label: ((Double) -> String)?
    /// What a value is written as for VoiceOver: "82.4 kg".
    let spoken: (Double) -> String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var position: ScrollPosition
    @State private var offset: CGFloat
    /// Only a finger, or the glide after it, sets the value. Following a value set elsewhere must not.
    @State private var isTouched = false

    private static let height: CGFloat = 62
    private static let markHeight: CGFloat = 40
    private static let base: CGFloat = 20
    private static let dot: CGFloat = 12

    /// The room a dot over the marks needs.
    private var fullHeight: CGFloat { lastTime == nil && protein == nil ? Self.height : Self.height + Self.dot }

    init(
        _ title: String,
        value: Binding<Double>,
        scale: RulerScale,
        gap: CGFloat = 11,
        lastTime: Double? = nil,
        protein: Double? = nil,
        aim: ClosedRange<Double>? = nil,
        label: ((Double) -> String)? = nil,
        spoken: @escaping (Double) -> String
    ) {
        self.title = title
        _value = value
        self.scale = scale
        self.gap = gap
        self.lastTime = lastTime
        self.protein = protein
        self.aim = aim
        self.label = label
        self.spoken = spoken
        let start = CGFloat(scale.mark(for: value.wrappedValue)) * gap
        _position = State(initialValue: ScrollPosition(x: start))
        _offset = State(initialValue: start)
    }

    var body: some View {
        GeometryReader { geometry in
            ScrollView(.horizontal) {
                // The first mark is under the middle at the start, and the last one at the end.
                Color.clear.frame(width: geometry.size.width + CGFloat(scale.lastMark) * gap, height: fullHeight)
            }
            .scrollIndicators(.hidden)
            .scrollPosition($position)
            .scrollTargetBehavior(MarkTargetBehavior(gap: gap, glides: !reduceMotion))
            .background { marks.allowsHitTesting(false) }
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.x } action: { _, new in
                offset = new
                guard isTouched else { return }
                let settled = scale.value(at: Int((new / gap).rounded()))
                if settled != value { value = settled }
            }
            .onScrollPhaseChange { _, phase in
                switch phase {
                case .tracking, .interacting, .decelerating: isTouched = true
                case .animating, .idle: isTouched = false
                @unknown default: isTouched = false
                }
            }
        }
        .frame(height: fullHeight)
        .overlay(alignment: .bottom) {
            Capsule()
                .fill(.tint)
                .frame(width: Spacing.xs, height: Self.markHeight)
                .padding(.bottom, Self.base)
                .allowsHitTesting(false)
        }
        .onChange(of: value) { _, new in
            guard !isTouched else { return }
            withReducedMotionAnimation(.plate) { position.scrollTo(x: CGFloat(scale.mark(for: new)) * gap) }
        }
        .sensoryFeedback(trigger: scale.mark(for: value)) { _, _ in isTouched ? .selection : nil }
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityValue(Text(verbatim: spoken(value)))
        .accessibilityAdjustableAction { direction in
            let mark = scale.mark(for: value)
            switch direction {
            case .increment: value = scale.value(at: mark + 1)
            case .decrement: value = scale.value(at: mark - 1)
            @unknown default: break
            }
        }
    }

    private var marks: some View {
        Canvas { context, size in
            draw(aim, in: &context, size: size)
            for mark in scale.visibleMarks(offset: offset, width: size.width, gap: gap) {
                let middle = size.width / 2 + CGFloat(mark) * gap - offset
                let isNumbered = scale.isNumbered(mark)
                let height: CGFloat = isNumbered ? 26 : 14
                let tick = CGRect(x: middle - 1, y: size.height - Self.base - height, width: 2, height: height)
                context.fill(Path(roundedRect: tick, cornerRadius: 1), with: .color(.inkTertiary))
                if isNumbered {
                    let number = Text(verbatim: name(of: scale.value(at: mark)))
                        .font(.system(.footnote, design: .rounded, weight: .medium))
                        .foregroundStyle(.inkSecondary)
                    context.draw(number, at: CGPoint(x: middle, y: size.height), anchor: .bottom)
                }
            }
            // One the scale doesn't reach has no place on it: a dot at its end would say something else.
            for (value, color) in [(protein, Color.protein), (lastTime, .doneMark)] {
                guard let value, scale.range.contains(value) else { continue }
                let middle = point(of: value, width: size.width)
                let dot = CGRect(x: middle - Self.dot / 2, y: 0, width: Self.dot, height: Self.dot)
                context.fill(Path(ellipseIn: dot), with: .color(color))
            }
        }
        // The numbers have the room between two marks and no more.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}

private extension Ruler {
    func name(of value: Double) -> String {
        label?(value) ?? value.formatted(.number.precision(.fractionLength(0...2)))
    }

    func point(of value: Double, width: CGFloat) -> CGFloat {
        width / 2 + CGFloat(scale.position(of: value)) * gap - offset
    }

    func draw(_ aim: ClosedRange<Double>?, in context: inout GraphicsContext, size: CGSize) {
        guard let aim else { return }
        let left = point(of: aim.lowerBound, width: size.width) - Spacing.s
        let right = point(of: aim.upperBound, width: size.width) + Spacing.s
        let band = CGRect(x: left, y: size.height - Self.base - 32, width: right - left, height: 34)
        context.fill(Path(roundedRect: band, cornerRadius: Radius.s), with: .color(.doneArea))
    }
}

/// Lands on a mark. A flick glides to it; with Reduce Motion it stops at the mark under the finger.
private struct MarkTargetBehavior: ScrollTargetBehavior {
    let gap: CGFloat
    let glides: Bool

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        let wanted = glides ? target.rect.minX : context.originalTarget.rect.minX
        target.rect.origin.x = (wanted / gap).rounded() * gap
    }
}
