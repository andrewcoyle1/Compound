//
//  UnloadableCard.swift
//  Compound
//

import SwiftUI

/// Under the rulers when the weight can't be made in this gym: the nearest it can, and the plate or
/// dumbbell that would do it.
struct UnloadableCard: View {
    static let scrollID = "UnloadableCard"

    let weight: UnloadableWeight
    let gymName: String?
    /// A total as the figure above it reads.
    let text: (Double) -> String
    let onPick: (Double) -> Void
    let onAdd: (RackDraft) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
                Image(systemName: Symbol.warning).foregroundStyle(.warning).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text("\(text(weight.total)) can't be loaded").plateFont(.plateTitle)
                    if let gymName, !gymName.isEmpty {
                        Text("with what's at \(gymName)").plateFont(.detail).foregroundStyle(.inkSecondary)
                    }
                }
            }
            .accessibilityElement(children: .combine)
            AdaptiveStack(spacing: Spacing.s) {
                ForEach([weight.below, weight.above].compactMap { $0 }, id: \.self) { total in
                    Button { onPick(total) } label: { Text(verbatim: text(total)) }
                        .buttonStyle(PlateQuietStyle(isWide: true))
                }
            }
            if let missing = weight.missing {
                Button { onAdd(missing) } label: { Label(title(of: missing), systemImage: Symbol.add) }
                    .buttonStyle(PlateQuietStyle(isWide: true))
                    .accessibilityHint("Adds it to this gym")
                    .accessibilityIdentifier("WorkoutTracker.addMissing")
            }
        }
        .padding(PlateMetrics.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface()
    }

    private func title(of draft: RackDraft) -> String {
        let weight = GymEquipmentFormat.weight(draft.weight, draft.unit)
        return draft.kind == .plate ? String(localized: "I Have \(weight) Plates") : String(localized: "I Have \(weight) Dumbbells")
    }
}

#Preview {
    VStack {
        if let weight = UnloadableWeight(
            total: 81,
            step: WeightStep(
                kind: .increment(2.5, min: 20, max: nil), chip: nil, baseWeight: 20,
                plates: [Plate(weight: 1.25), Plate(weight: 10), Plate(weight: 20)]
            ),
            equipment: [],
            gym: .mock,
            unit: .kilograms
        ) {
            UnloadableCard(weight: weight, gymName: "My Gym", text: { "\($0) kg" }, onPick: { _ in }, onAdd: { _ in })
        }
    }
    .padding()
    .background(Color.canvas)
}
