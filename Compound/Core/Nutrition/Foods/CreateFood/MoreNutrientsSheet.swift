//
//  MoreNutrientsSheet.swift
//  Compound
//

import SwiftUI

/// Everything else a label can say. One left blank isn't known, which is not the same as none.
struct MoreNutrientsSheet: View {
    @Binding var nutrients: NutrientMap
    /// What they are for: "100 g", "1 bar".
    let amount: String

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SheetFrame(detents: [.large]) {
            SheetTitle(title: String(localized: "More Nutrients"), detail: String(localized: "In \(amount). One left blank isn't known."))
            ForEach(Macros.allCases, id: \.self) { group in
                let keys = group.details.filter { !CreateFoodDraft.mainKeys.contains($0) }
                if !keys.isEmpty {
                    PlateRows(title: group.name) {
                        ForEach(keys, id: \.self) { key in
                            NumberRow(name: key.name, value: value(of: key), unit: key.unit, prompt: Format.placeholder)
                        }
                    }
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .footAction(String(localized: "Done"), symbol: Symbol.selected) { dismiss() }
    }

    private func value(of key: NutrientKey) -> Binding<Double?> {
        Binding(get: { nutrients[key] }, set: { nutrients[key] = $0 })
    }
}

#Preview {
    @Previewable @State var nutrients = FoodModel.mockRolledOats.nutrients
    MoreNutrientsSheet(nutrients: $nutrients, amount: "100 g")
}
