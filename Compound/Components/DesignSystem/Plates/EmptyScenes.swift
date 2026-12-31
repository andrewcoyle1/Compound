//
//  EmptyScenes.swift
//  Compound
//

import SwiftUI

/// A bar with nothing on it yet, and dashed plates where the first ones go.
struct EmptyBar: View {
    private static let box = CGSize(width: 330, height: 120)

    var body: some View {
        Canvas { context, size in
            let scale = size.width / Self.box.width
            context.scaleBy(x: scale, y: scale)
            let steel = GraphicsContext.Shading.color(.inkTertiary)
            context.fill(Path(roundedRect: CGRect(x: 60, y: 57, width: 210, height: 6), cornerRadius: 3), with: steel)
            for middle in [64.0, 266] {
                context.fill(Path(roundedRect: CGRect(x: middle - 4, y: 52, width: 8, height: 16), cornerRadius: 3), with: .color(.inkSecondary))
            }
            let dash = StrokeStyle(lineWidth: 2.5, dash: [6, 6])
            for (place, height) in [46.0, 38].enumerated() {
                for left in [44 - Double(place) * 15, 274 + Double(place) * 15] {
                    let plate = CGRect(x: left, y: 60 - height, width: 12, height: height * 2)
                    context.stroke(Path(roundedRect: plate, cornerRadius: 5), with: steel, style: dash)
                }
            }
        }
        .aspectRatio(Self.box.width / Self.box.height, contentMode: .fit)
        .frame(maxWidth: 240)
        .accessibilityHidden(true)
    }
}

/// An empty dinner plate.
struct EmptyDish: View {
    var body: some View {
        ZStack {
            Circle().fill(Color.surface).overlay { Circle().strokeBorder(Color.hairline, lineWidth: 1) }
            Circle().strokeBorder(.inkQuaternary, lineWidth: PlateMetrics.ring).padding(Spacing.xl)
        }
        .frame(width: 140, height: 140)
        .accessibilityHidden(true)
    }
}

#Preview {
    VStack(spacing: Spacing.xl) {
        EmptyBar()
        EmptyDish()
    }
    .padding()
    .background(Color.canvas)
}
