//
//  PickMusclesView.swift
//  Compound
//
//  What an exercise trains, on the map or by name. Whoever opens it does the saving.
//

import SwiftUI

struct PickMusclesDelegate {
    let name: String
    let muscles: [Muscles: MuscleTargetType]
    let onSave: @MainActor ([Muscles: MuscleTargetType]) -> Void
}

struct PickMusclesView: View {
    let delegate: PickMusclesDelegate
    let onClose: () -> Void

    @State private var muscles: [Muscles: MuscleTargetType]

    init(delegate: PickMusclesDelegate, onClose: @escaping () -> Void) {
        self.delegate = delegate
        self.onClose = onClose
        _muscles = State(initialValue: delegate.muscles)
    }

    private static let mapHeight: CGFloat = 260

    var body: some View {
        PlanPage(title: String(localized: "What it trains"), subtitle: delegate.name) {
            MuscleMap(shades: MuscleFocus(muscles).shades, onPick: pick)
                .frame(maxWidth: .infinity)
                .frame(height: Self.mapHeight)
                .padding(PlateMetrics.padding)
                .plateSurface()
            Text("tap twice if it only helps").plateFont(.note).foregroundStyle(.inkSecondary)
            MusclePickGrid(muscles: muscles, onPick: pick)
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close, action: onClose)
            }
        }
        .footAction(String(localized: "Save"), symbol: Symbol.selected, isEnabled: muscles != delegate.muscles) {
            delegate.onSave(muscles)
            onClose()
        }
        .sensoryFeedback(.selection, trigger: muscles)
        .reducedMotionAnimation(.plate, value: muscles)
    }

    private func pick(_ muscle: Muscles) { muscles.tap(muscle) }
}

@MainActor
protocol PickMusclesRouter: GlobalRouter {
    func showPickMusclesView(delegate: PickMusclesDelegate)
}

extension CoreRouter: PickMusclesRouter {
    func showPickMusclesView(delegate: PickMusclesDelegate) {
        router.showScreen(.sheet) { router in
            PickMusclesView(delegate: delegate, onClose: { router.dismissScreen() })
        }
    }
}

#Preview {
    NavigationStack {
        PickMusclesView(
            delegate: PickMusclesDelegate(name: "Landmine Row", muscles: [.lats: .primary, .biceps: .secondary], onSave: { _ in }),
            onClose: { }
        )
    }
}
