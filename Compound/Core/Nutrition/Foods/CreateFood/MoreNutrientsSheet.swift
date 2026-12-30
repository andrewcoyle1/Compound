//
//  MoreNutrientsSheet.swift
//  Compound
//

import SwiftUI

/// Everything else a label can say. One left blank isn't known, which is not the same as none.
struct MoreNutrientsSheet: View {
    @Binding var nutrients: NutrientMap

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                ForEach(Macros.allCases, id: \.self) { group in
                    Section(group.name) {
                        ForEach(group.details.filter { !CreateFoodDraft.mainKeys.contains($0) }, id: \.self) { key in
                            NumberField("0", value: value(of: key), unit: key.unit, label: key.name)
                        }
                    }
                }
            }
            .navigationTitle("More Nutrients")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm) { dismiss() }
                }
            }
        }
    }

    private func value(of key: NutrientKey) -> Binding<Double?> {
        Binding(get: { nutrients[key] }, set: { nutrients[key] = $0 })
    }
}

#Preview {
    @Previewable @State var nutrients = FoodModel.mockRolledOats.nutrients
    MoreNutrientsSheet(nutrients: $nutrients)
}
