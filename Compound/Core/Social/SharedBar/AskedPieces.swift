//
//  AskedPieces.swift
//  Compound
//
//  Being asked into a challenge or a group: who asks, and the two answers.
//

import SwiftUI

/// Who asks, large, and what into.
struct AskedHeader: View {
    struct Face: Identifiable {
        let id: String
        let name: String
        let imageUrl: String?
        let hue: Int?
    }

    let faces: [Face]
    let title: String
    let detail: String

    private static let alone: CGFloat = 88
    private static let several: CGFloat = 70

    var body: some View {
        VStack(spacing: Spacing.m) {
            HStack(spacing: -Spacing.m) {
                ForEach(faces.prefix(3)) { face in
                    PersonFace(name: face.name, imageUrl: face.imageUrl, hue: face.hue, size: faces.count > 1 ? Self.several : Self.alone)
                        .padding(2)
                        .background(Color.canvas, in: .circle)
                }
            }
            VStack(spacing: Spacing.xs) {
                Text(verbatim: title).plateFont(.footFigure).accessibilityAddTraits(.isHeader)
                Text(verbatim: detail).plateFont(.body).foregroundStyle(.inkSecondary)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Spacing.l)
    }
}

/// Yes, and a no that nobody is told of.
struct AskedFoot: View {
    let isAnswering: Bool
    let onJoin: () -> Void
    let onNotNow: () -> Void

    var body: some View {
        HStack(spacing: Spacing.s) {
            Button("Join", systemImage: Symbol.selected, action: onJoin)
                .buttonStyle(.platePrimaryWide)
                .accessibilityIdentifier("Asked.join")
            Button("Not Now", action: onNotNow)
                .buttonStyle(.plateQuietWide)
                .accessibilityIdentifier("Asked.notNow")
        }
        .disabled(isAnswering)
    }
}

#Preview {
    VStack {
        AskedHeader(
            faces: [
                .init(id: "1", name: "Sam", imageUrl: nil, hue: 0), .init(id: "2", name: "Maya", imageUrl: nil, hue: 1),
                .init(id: "3", name: "Rosa", imageUrl: nil, hue: 2)
            ],
            title: "Sam asks you into Garage Crew", detail: "Sam, Maya and Rosa are in it."
        )
        AskedFoot(isAnswering: false, onJoin: { }, onNotNow: { })
    }
    .padding()
    .background(Color.canvas)
}
