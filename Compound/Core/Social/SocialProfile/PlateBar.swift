//
//  PlateBar.swift
//  Compound
//

import SwiftUI

/// Every plate someone has earned on one bar, the newest in front. Tap another, or swipe, and it comes forward.
struct PlateBar: View {
    let plates: [ProfilePlate]

    /// Nil shows the newest one earned.
    @State private var frontId: String?

    private static let plate: CGFloat = 204
    private static let height: CGFloat = 222
    private static let rod: CGFloat = 12
    private static let rim: CGFloat = 5
    /// How far the next plate along sits from the one in front, and each after that from the one before.
    private static let firstStep: CGFloat = 140
    private static let step: CGFloat = 40
    /// How much of a plate its words take. Narrower behind the front one, which would cover their start.
    private static let words: CGFloat = 0.62
    private static let wordsBehind: CGFloat = 0.5
    private static let swipe: CGFloat = 20
    /// Further along than this they are off the screen.
    private static let inSight = 6

    private var front: Int { Self.front(in: plates, id: frontId) }

    static func front(in plates: [ProfilePlate], id: String?) -> Int {
        plates.firstIndex { $0.id == id } ?? plates.lastIndex { $0.milestone.isEarned } ?? 0
    }

    var body: some View {
        VStack(spacing: Spacing.s) {
            ZStack {
                // Under every plate: the ones beside the front one sit below zero.
                Rectangle().fill(.inkQuaternary).frame(height: Self.rod).zIndex(-Double(plates.count + 1))
                ForEach(Array(plates.enumerated()), id: \.element.id) { index, plate in
                    Button { move(to: index) } label: { drawn(plate, isFront: index == front) }
                        .buttonStyle(.platePress)
                        .scaleEffect(Self.scale(index - front))
                        .offset(x: Self.offset(index - front))
                        .zIndex(Double(-abs(index - front)))
                        .opacity(abs(index - front) > Self.inSight ? 0 : 1)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: Self.height)
            .contentShape(.rect)
            .clipped()
            .simultaneousGesture(DragGesture(minimumDistance: Self.swipe).onEnded { drag in
                guard abs(drag.translation.width) > abs(drag.translation.height) else { return }
                move(to: front + (drag.translation.width < 0 ? 1 : -1))
            })
            if plates.indices.contains(front) {
                Text(verbatim: plates[front].caption())
                    .plateFont(.plateTitle)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, Spacing.l)
                    .contentTransition(.opacity)
            }
        }
        .vibrates(.selection, trigger: front)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Your plates")
        .accessibilityValue(Text(verbatim: spoken))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: move(to: front + 1)
            case .decrement: move(to: front - 1)
            @unknown default: break
            }
        }
    }

    private var spoken: String {
        guard plates.indices.contains(front) else { return "" }
        return plates[front].milestone.title + ", " + plates[front].caption()
    }

    private func move(to index: Int) {
        guard plates.indices.contains(index) else { return }
        withReducedMotionAnimation(.plate) { frontId = plates[index].id }
    }

    /// A rim of the card's own color keeps one plate clear of the next.
    private func drawn(_ plate: ProfilePlate, isFront: Bool) -> some View {
        MilestonePlate(milestone: plate.milestone, size: Self.plate, wordsWidth: isFront ? Self.words : Self.wordsBehind)
            .padding(Self.rim)
            .background(Color.surface, in: .circle)
            .padding(-Self.rim)
            .contentShape(.circle)
    }

    private static func offset(_ place: Int) -> CGFloat {
        let along = CGFloat(min(abs(place), inSight + 1))
        guard along > 0 else { return 0 }
        // Each a little closer to the last, as plates further down a bar look.
        let distance = firstStep + (along - 1) * step - (along - 1) * (along - 1) * 2
        return place < 0 ? -distance : distance
    }

    private static func scale(_ place: Int) -> CGFloat {
        place == 0 ? 1 : 0.66 * pow(0.84, CGFloat(abs(place) - 1))
    }
}

#Preview {
    let sessions = (0..<112).map { index in
        WorkoutSessionModel(
            id: "\(index)", authorId: "me", name: "Leg Day", dateCreated: .now.addingTimeInterval(-Double(112 - index) * 2.6 * 86_400), exercises: [],
            weekStreakCount: index / 9
        )
    }
    VStack {
        PlateBar(plates: ProfilePlate.bar(sessions: sessions, streak: 14))
        PlateBar(plates: ProfilePlate.bar(sessions: [], streak: 0))
    }
    .background(Color.surface)
}
