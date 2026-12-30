//
//  LoadedBar.swift
//  Compound
//

import SwiftUI

/// A bar loaded with one plate for each round, taller for one with more sets. A round not done is a hollow
/// plate. With `onPick` the plates are buttons, and the picked one is lifted and black.
struct LoadedBar: View {

    struct Plate: Identifiable, Equatable {
        /// The round, from 1.
        let id: Int
        /// How tall it is, 0 to 1.
        let share: Double
        var isMissed = false
        /// The number on it, where that isn't its id.
        var number: Int?
        let spoken: String
    }

    let plates: [Plate]
    var picked: Int?
    var height: CGFloat = 150
    /// A plan's own color, which drops the numbers: black words can't be read on every one.
    var colour: Color?
    var onPick: ((Int) -> Void)?

    private enum Metrics {
        static let bar: CGFloat = 12
        static let collar = CGSize(width: 14, height: 34)
        static let before: CGFloat = 34
        static let gap: CGFloat = 5
        static let widest: CGFloat = 46
        static let shortest: CGFloat = 0.42
        static let lift: CGFloat = 10
        static let radius: CGFloat = 12
    }

    var body: some View {
        HStack(spacing: Metrics.gap) {
            RoundedRectangle(cornerRadius: Radius.s, style: .continuous)
                .fill(.inkSecondary)
                .frame(width: Metrics.collar.width, height: Metrics.collar.height)
                .padding(.leading, Metrics.before)
                .accessibilityHidden(true)
            ForEach(plates) { plate in
                if let onPick {
                    Button { onPick(plate.id) } label: { face(plate) }
                        .buttonStyle(.platePress)
                        .accessibilityLabel(plate.spoken)
                        .accessibilityAddTraits(plate.id == picked ? .isSelected : [])
                } else {
                    face(plate)
                }
            }
            Spacer(minLength: Spacing.l)
        }
        .frame(height: height)
        .background {
            Capsule().fill(.inkTertiary).frame(height: Metrics.bar).accessibilityHidden(true)
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .reducedMotionAnimation(.plate, value: picked)
        .sensoryFeedback(.selection, trigger: picked)
        .modifier(Spoken(text: onPick == nil ? plates.map(\.spoken).joined(separator: ". ") : nil))
    }

    private func face(_ plate: Plate) -> some View {
        let isPicked = plate.id == picked
        let room = height - Metrics.lift * 2
        let tall = room * (Metrics.shortest + (1 - Metrics.shortest) * min(1, max(0, plate.share)))
        return Text(plate.number ?? plate.id, format: .number)
            .plateFont(.figureMini)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .foregroundStyle(colour != nil ? .clear : isPicked ? Color.onAccent : plate.isMissed ? .inkSecondary : .inkPrimary)
            .frame(maxWidth: Metrics.widest)
            .frame(height: tall)
            .background {
                let shape = RoundedRectangle(cornerRadius: Metrics.radius, style: .continuous)
                if let colour {
                    shape.fill(colour)
                } else if isPicked {
                    shape.fill(.tint)
                } else if plate.isMissed {
                    DashedOutline(radius: Metrics.radius)
                } else {
                    // Solid under the soft orange, so that the bar doesn't show through it.
                    shape.fill(Color.surface).overlay { shape.fill(Color.doneArea) }
                }
            }
            .frame(maxHeight: .infinity)
            .contentShape(.rect)
            .offset(y: isPicked ? -Metrics.lift : 0)
    }

    /// A bar with nothing to tap is read as one thing.
    private struct Spoken: ViewModifier {
        let text: String?

        func body(content: Content) -> some View {
            if let text {
                content.accessibilityElement(children: .ignore).accessibilityLabel(text)
            } else {
                content
            }
        }
    }
}

extension LoadedBar.Plate {

    /// The rounds of a block that is done.
    static func plates(of block: FinishedBlock) -> [LoadedBar.Plate] {
        let most = max(block.rounds.map(\.sets).max() ?? 0, 1)
        return block.rounds.enumerated().compactMap { index, round in
            guard round.planned > 0 else { return nil }
            return LoadedBar.Plate(
                id: index + 1,
                share: Double(round.sets) / Double(most),
                isMissed: round.done == 0,
                spoken: BlockWords.round(index + 1, of: block)
            )
        }
    }

    /// The rounds of one still to do, by the sets each asks for.
    static func plates(of mesocycle: Mesocycle) -> [LoadedBar.Plate] {
        let rounds = 1...max(mesocycle.numMicrocycles, 1)
        let sets = rounds.map { round in
            let planned = mesocycle.workoutTemplates.reduce(0) { $0 + $1.asTrained(inRound: round).plannedSets }
            return MesocycleSchedule.isDeload(cycleIndex: round, of: mesocycle) ? MesocycleDeload.setCount(from: planned) : planned
        }
        let most = max(sets.max() ?? 0, 1)
        return zip(rounds, sets).map { round, sets in
            LoadedBar.Plate(id: round, share: Double(sets) / Double(most), spoken: String(localized: "Round \(round), \(Format.sets(Double(sets)))"))
        }
    }
}

#Preview {
    @Previewable @State var picked: Int? = 5
    VStack(spacing: Spacing.xl) {
        LoadedBar(
            plates: (1...6).map { LoadedBar.Plate(id: $0, share: Double($0) / 6, isMissed: $0 == 4, spoken: "Round \($0)") },
            picked: picked,
            onPick: { picked = $0 }
        )
        LoadedBar(plates: (1...12).map { LoadedBar.Plate(id: $0, share: 0.8, spoken: "Round \($0)") }, height: 110)
    }
    .padding()
    .background(Color.canvas)
}
