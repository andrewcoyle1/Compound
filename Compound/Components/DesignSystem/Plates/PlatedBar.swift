//
//  PlatedBar.swift
//  Compound
//

import SwiftUI

/// A bar with a plate for each part, as wide as its share, and a dashed line where it usually ends. With no
/// plates, a dashed outline as wide as the usual.
struct PlatedBar: View {
    let parts: [Double]
    let usual: Double?
    /// What the whole width stands for.
    let scale: Double
    var isPicked = false

    private enum Metrics {
        static let tall: CGFloat = 44
        static let low: CGFloat = 34
        static let bar: CGFloat = 8
        static let gap: CGFloat = 3
        static let least: CGFloat = 4
        static let marker: CGFloat = 3
        static let markerDash: [CGFloat] = [5, 4]
        static let height: CGFloat = 54
    }

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(isPicked ? Color.onAccent.opacity(0.25) : .quietFill).frame(height: Metrics.bar)
                HStack(spacing: Metrics.gap) {
                    ForEach(Array(parts.enumerated()), id: \.offset) { index, part in
                        RoundedRectangle(cornerRadius: Radius.s, style: .continuous)
                            .fill(.doneMark)
                            .frame(
                                width: max(length(part, in: width) - Metrics.gap, Metrics.least),
                                height: index.isMultiple(of: 2) ? Metrics.tall : Metrics.low
                            )
                    }
                }
                if let usual { marker(at: length(usual, in: width)) }
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: Metrics.height)
        .reducedMotionAnimation(.plate, value: parts)
        .accessibilityHidden(true)
    }

    private func length(_ amount: Double, in width: CGFloat) -> CGFloat {
        scale > 0 ? width * CGFloat(min(amount / scale, 1)) : 0
    }

    @ViewBuilder
    private func marker(at place: CGFloat) -> some View {
        if parts.isEmpty {
            DashedOutline(radius: Radius.s).frame(width: max(place, Metrics.least), height: Metrics.tall)
        } else {
            Path { path in
                path.move(to: CGPoint(x: place, y: 0))
                path.addLine(to: CGPoint(x: place, y: Metrics.height))
            }
            .stroke(isPicked ? Color.onAccent : .inkPrimary, style: StrokeStyle(lineWidth: Metrics.marker, dash: Metrics.markerDash))
        }
    }
}

#Preview {
    VStack {
        PlatedBar(parts: [4, 4, 3, 4, 3], usual: 17, scale: 20)
        PlatedBar(parts: [5, 4, 3, 2], usual: 18, scale: 20)
        PlatedBar(parts: [], usual: 16, scale: 20)
    }
    .padding()
}
