//
//  BalanceBeam.swift
//  Compound
//

import SwiftUI

/// Two stacks on a beam, which goes down on the heavier side. The left one is soft orange and the right one,
/// which it is held against, gray.
struct BalanceBeam: View {

    struct Side: Equatable {
        let name: String
        let value: String
        let amount: Double
    }

    let left: Side
    let right: Side

    private enum Metrics {
        static let stack = CGSize(width: 92, height: 88)
        static let tallest: CGFloat = 124
        static let shortest: CGFloat = 24
        static let slices = 4
        static let slice: CGFloat = 3
        static let pan: CGFloat = 116
        static let bar: CGFloat = 8
        /// From the middle to where a pan hangs.
        static let reach: CGFloat = 113
        static let beam: CGFloat = 262
        static let foot = CGSize(width: 44, height: 50)
        /// Degrees for a side as heavy again as the other, and the most it ever goes.
        static let tilt: Double = 35
        static let steepest: Double = 9
        static let radius: CGFloat = 14
    }

    /// Positive when the left is heavier.
    private var degrees: Double {
        guard right.amount > 0 else { return 0 }
        let tilt = (left.amount - right.amount) / right.amount * Metrics.tilt
        return min(max(tilt, -Metrics.steepest), Metrics.steepest)
    }

    private var drop: CGFloat { Metrics.reach * CGFloat(sin(degrees * .pi / 180)) }

    var body: some View {
        VStack(spacing: Spacing.xs) {
            ZStack(alignment: .bottom) {
                Capsule()
                    .fill(.inkPrimary)
                    .frame(width: Metrics.beam, height: Metrics.bar)
                    .rotationEffect(.degrees(-degrees))
                side(left, fill: Color.doneMark).offset(x: -Metrics.reach, y: drop - Metrics.bar)
                side(right, fill: Color.inkSecondary).offset(x: Metrics.reach, y: -drop - Metrics.bar)
            }
            .frame(maxWidth: .infinity)
            HStack(alignment: .top, spacing: 0) {
                words(left)
                Triangle().fill(.inkPrimary).frame(width: Metrics.foot.width, height: Metrics.foot.height)
                words(right)
            }
        }
        .reducedMotionAnimation(.plate, value: [left, right])
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(left.name), \(left.value). \(right.name), \(right.value)"))
    }

    private func side(_ side: Side, fill: Color) -> some View {
        let share = right.amount > 0 ? CGFloat(side.amount / right.amount) : 1
        let height = min(max(Metrics.stack.height * share, Metrics.shortest), Metrics.tallest)
        return VStack(spacing: Spacing.xs) {
            Rectangle()
                .fill(fill)
                .frame(width: Metrics.stack.width, height: height)
                .overlay(alignment: .bottom) { slices }
                .clipShape(.rect(cornerRadius: Metrics.radius, style: .continuous))
            Capsule().fill(.inkPrimary).frame(width: Metrics.pan, height: Metrics.bar)
        }
    }

    /// The same slices on both sides, so that more of them is more.
    private var slices: some View {
        VStack(spacing: Metrics.stack.height / CGFloat(Metrics.slices) - Metrics.slice) {
            ForEach(0..<Metrics.slices + 1, id: \.self) { _ in
                Color.canvas.frame(height: Metrics.slice)
            }
        }
        .offset(y: Metrics.slice)
    }

    private func words(_ side: Side) -> some View {
        VStack(spacing: 0) {
            Text(verbatim: side.value).plateFont(.figure).contentTransition(.numericText())
            Text(verbatim: side.name).plateFont(.noteStrong).foregroundStyle(.inkSecondary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity)
        .padding(.top, Spacing.l)
    }

    private struct Triangle: Shape {
        func path(in rect: CGRect) -> Path {
            Path { path in
                path.move(to: CGPoint(x: rect.midX, y: rect.minY))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
                path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
                path.closeSubpath()
            }
        }
    }
}

/// Bars that hang under a line or stand on it. Under is soft orange, over gray, the picked one black, and one
/// with nothing to say is an empty outline across the line. A bar is a button.
struct BalanceBars: View {

    struct Bar: Identifiable, Equatable {
        let id: Date
        let label: String?
        /// Under the line where it is negative. Nil is left out.
        let amount: Double?
        let isPicked: Bool
        let spoken: String
    }

    let bars: [Bar]
    let onPick: (Date) -> Void

    private enum Metrics {
        static let reach: CGFloat = 42
        /// What fills the reach, unless a bar goes past it, so that a small gap looks small.
        static let scale: Double = 900
        static let empty: CGFloat = 28
        static let least: CGFloat = 3
        static let line: CGFloat = 2
        static let radius: CGFloat = 9
        static let gap: CGFloat = 7
    }

    private var scale: Double { max(Metrics.scale, bars.compactMap(\.amount).map(abs).max() ?? 0) }

    var body: some View {
        VStack(spacing: Spacing.xs) {
            HStack(spacing: Metrics.gap) {
                ForEach(bars) { bar in
                    Button { onPick(bar.id) } label: { face(bar) }
                        .buttonStyle(.platePress)
                        .accessibilityLabel(Text(verbatim: bar.spoken))
                        .accessibilityAddTraits(bar.isPicked ? .isSelected : [])
                }
            }
            .overlay {
                Rectangle().fill(.inkPrimary).frame(height: Metrics.line).allowsHitTesting(false).accessibilityHidden(true)
            }
            HStack(spacing: Metrics.gap) {
                ForEach(bars) { bar in
                    Text(verbatim: bar.label ?? "")
                        .plateFont(.noteStrong)
                        .foregroundStyle(bar.isPicked ? .inkPrimary : .inkSecondary)
                        .fixedSize()
                        .frame(maxWidth: .infinity)
                }
            }
            .accessibilityHidden(true)
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .reducedMotionAnimation(.plate, value: bars)
        .sensoryFeedback(.selection, trigger: bars.first(where: \.isPicked)?.id)
    }

    private func face(_ bar: Bar) -> some View {
        ZStack {
            if let amount = bar.amount {
                let height = max(CGFloat(abs(amount) / scale) * Metrics.reach, Metrics.least)
                UnevenRoundedRectangle(cornerRadii: corners(isOver: amount > 0, height: height), style: .continuous)
                    .fill(fill(bar, isOver: amount > 0))
                    .frame(height: height)
                    .offset(y: amount > 0 ? -height / 2 : height / 2)
            } else {
                DashedOutline(radius: Metrics.radius)
                    .frame(height: Metrics.empty)
                    .overlay {
                        if bar.isPicked {
                            RoundedRectangle(cornerRadius: Metrics.radius, style: .continuous).fill(.quietFill)
                        }
                    }
            }
        }
        .frame(maxWidth: .infinity, minHeight: Metrics.reach * 2)
        .contentShape(.rect)
    }

    private func fill(_ bar: Bar, isOver: Bool) -> AnyShapeStyle {
        if bar.isPicked { return AnyShapeStyle(.tint) }
        return AnyShapeStyle(isOver ? Color.inkSecondary : Color.doneMark)
    }

    /// Flat where it meets the line.
    private func corners(isOver: Bool, height: CGFloat) -> RectangleCornerRadii {
        let radius = min(Metrics.radius, height)
        return isOver
            ? RectangleCornerRadii(topLeading: radius, topTrailing: radius)
            : RectangleCornerRadii(bottomLeading: radius, bottomTrailing: radius)
    }
}

#Preview {
    let start = Calendar.current.startOfDay(for: .now)
    VStack(spacing: Spacing.xl) {
        BalanceBeam(
            left: .init(name: "Eaten", value: "2,413", amount: 2_413),
            right: .init(name: "Burned", value: "2,600", amount: 2_600)
        )
        BalanceBars(
            bars: [-350, -420, 920, nil, -310, -520, -440].enumerated().map { index, amount in
                .init(
                    id: start.addingTimeInterval(Double(index) * 86_400), label: "W",
                    amount: amount, isPicked: index == 4, spoken: "Day"
                )
            }
        ) { _ in }
    }
    .padding()
    .frame(maxHeight: .infinity)
    .background(Color.canvas)
}
