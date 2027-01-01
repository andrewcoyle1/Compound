//
//  MusclePickGrid.swift
//  Compound
//

import SwiftUI

/// Every muscle, three across. Black trains it, a ring only helps, and each says so.
struct MusclePickGrid: View {
    let muscles: [Muscles: MuscleTargetType]
    let onPick: (Muscles) -> Void

    var body: some View {
        PlateGrid(columns: 3) {
            ForEach(CreateExercisePresenter.muscles, id: \.self) { plate($0) }
        }
    }

    private func plate(_ muscle: Muscles) -> some View {
        let target = muscles[muscle]
        return Button { onPick(muscle) } label: {
            VStack(spacing: 0) {
                Text(verbatim: muscle.name).plateFont(.detailStrong).lineLimit(2).minimumScaleFactor(0.7)
                switch target {
                case .primary: Text("trains").plateFont(.note)
                case .secondary: Text("helps").plateFont(.note)
                case nil: EmptyView()
                }
            }
            .multilineTextAlignment(.center)
            .padding(Spacing.xs)
            .frame(maxWidth: .infinity, minHeight: PlateMetrics.key, maxHeight: .infinity)
            .plateSurface(target == .primary ? .picked : .surface, isRinged: target == .secondary, radius: PlateMetrics.keyRadius)
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(target == nil ? .isButton : [.isButton, .isSelected])
        .accessibilityIdentifier("CreateExercise.muscle.\(muscle.name)")
    }
}

#Preview {
    MusclePickGrid(muscles: [.lats: .primary, .biceps: .secondary]) { _ in }
        .padding()
        .background(Color.canvas)
}
