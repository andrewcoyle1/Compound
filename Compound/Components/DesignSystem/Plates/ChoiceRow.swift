//
//  ChoiceRow.swift
//  Compound
//

import SwiftUI

/// One way on, across the page: a symbol, what it is and what it comes to. The picked one is black. One is
/// picked for the person, and nothing happens until the button at the foot.
struct ChoiceRow: View {
    let title: String
    var detail: String?
    let symbol: String
    let isPicked: Bool
    let action: () -> Void

    private var surface: PlateSurface { isPicked ? .picked : .surface }

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.l) {
                Image(systemName: symbol)
                    .plateFont(.plateTitle)
                    .frame(width: ControlSize.icon)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(verbatim: title).plateFont(.plateTitle)
                    if let detail {
                        Text(verbatim: detail).plateFont(.detail).foregroundStyle(surface.softInk)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(Spacing.l)
            .frame(minHeight: PlateMetrics.actionWide)
            .plateSurface(surface)
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isPicked ? [.isButton, .isSelected] : .isButton)
        .sensoryFeedback(.selection, trigger: isPicked) { _, isPicked in isPicked }
    }
}

#Preview {
    @Previewable @State var picked = 0
    VStack(spacing: PlateMetrics.gap) {
        ChoiceRow(title: "Strength", detail: "4 rounds, 3 workouts each", symbol: Symbol.macrocycle, isPicked: picked == 0) { picked = 0 }
        ChoiceRow(title: "An easy round first", detail: "about half the sets", symbol: Symbol.nutrition, isPicked: picked == 1) { picked = 1 }
        ChoiceRow(title: "No plan for now", symbol: Symbol.pause, isPicked: picked == 2) { picked = 2 }
    }
    .padding()
    .background(Color.canvas)
}
