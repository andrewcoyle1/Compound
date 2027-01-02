//
//  ShareCardPieces.swift
//  Compound
//
//  What the share cards have in common.
//

import SwiftUI

extension Color {
    /// The app's accent, by its asset's name: `ImageRenderer` draws `Color.accentColor` in the system's blue.
    static let cardAccent = Color("AccentColor")
}

extension View {
    /// The ground of a card that looks the same in light and in dark: black words on the soft orange of something done.
    func softOrangeCard() -> some View {
        background(Color.doneMark)
            .foregroundStyle(Color.onDone)
            .environment(\.colorScheme, .light)
            // A picture of a fixed size: on screen it reads as the one that is shared.
            .dynamicTypeSize(.large)
    }
}

/// The app's mark, standing still.
struct CardMark: View {
    let size: CGFloat
    var middle: Color = .markMiddle

    var body: some View {
        Canvas { context, canvas in
            let scale = canvas.width / MarkShape.bounds.width
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: -MarkShape.bounds.minX, y: -MarkShape.bounds.minY)
            context.fill(MarkShape.middle, with: .color(middle))
            context.fill(MarkShape.plate, with: .color(.inkPrimary))
        }
        .frame(width: size, height: size)
    }
}

struct CardWordmark: View {
    var middle: Color = .markMiddle

    var body: some View {
        HStack(spacing: 6) {
            CardMark(size: 20, middle: middle)
            Text(verbatim: "Compound").font(.system(size: 14, weight: .heavy, design: .rounded)).fixedSize()
        }
        .foregroundStyle(Color.inkPrimary)
    }
}
