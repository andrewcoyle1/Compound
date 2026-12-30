//
//  FoodLibraryPlate.swift
//  Compound
//

import SwiftUI

/// A food or a recipe of one's own: what it comes to, and a + that logs that much of it. The rest of the
/// plate opens it.
struct FoodLibraryPlate: View {
    let name: String
    var detail: String?
    var isFavourite = false
    /// What the figures are for, and what the + logs.
    let nutrients: NutrientMap
    let amount: String
    let onOpen: () -> Void
    let onLog: () -> Void

    private var shares: [Double] {
        MealDay.energyShares(
            protein: nutrients[.protein] ?? 0,
            carbs: nutrients[.carbs] ?? 0,
            fat: nutrients[.fatTotal] ?? 0
        )
    }

    var body: some View {
        // The + is laid over the button, not in it: a button inside a button never gets its tap.
        Button(action: onOpen) { face }
            .buttonStyle(.platePress)
            .overlay(alignment: .bottomTrailing) { add }
            .accessibilityElement(children: .contain)
    }

    private var face: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            HStack(alignment: .top, spacing: Spacing.xs) {
                Text(verbatim: name).plateFont(.plateTitle).lineLimit(2)
                Spacer(minLength: 0)
                if isFavourite {
                    Image(systemName: Symbol.favoriteOn)
                        .plateFont(.note)
                        .foregroundStyle(.inkSecondary)
                        .accessibilityLabel("Favorite")
                }
                FoodArt(name: name)
            }
            if let detail {
                Text(verbatim: detail).plateFont(.note).foregroundStyle(.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: Spacing.s)
            Figure(nutrients[.calories].map(NutrientLine.whole) ?? "?", unit: "kcal", font: .figure)
                .padding(.trailing, PlateMetrics.target)
            Text("in \(amount)")
                .plateFont(.note)
                .foregroundStyle(.inkSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.trailing, PlateMetrics.target)
            EnergyBar(shares: shares).opacity(shares.count == 3 ? 1 : 0).padding(.top, Spacing.s)
        }
        .multilineTextAlignment(.leading)
        .padding(PlateMetrics.padding)
        .frame(maxWidth: .infinity, minHeight: PlateMetrics.height, maxHeight: .infinity, alignment: .topLeading)
        .plateSurface()
        .accessibilityElement(children: .combine)
    }

    private var add: some View {
        Button(action: onLog) {
            Image(systemName: Symbol.add)
                .plateFont(.detailStrong)
                .foregroundStyle(.inkPrimary)
                .frame(width: PlateMetrics.stepCircle, height: PlateMetrics.stepCircle)
                .background(.quietFill, in: .circle)
                .frame(width: PlateMetrics.target, height: PlateMetrics.target)
                .contentShape(.rect)
        }
        .buttonStyle(.platePress)
        .padding(.trailing, Spacing.s)
        .padding(.bottom, Spacing.xl)
        .accessibilityLabel(Text("Log \(name), \(amount)"))
    }
}

/// The search field in a library's foot, with whatever else finds what is looked for beside it.
struct LibrarySearchField: View {
    let prompt: LocalizedStringKey
    @Binding var text: String

    @FocusState private var isTyping: Bool

    var body: some View {
        HStack(spacing: Spacing.s) {
            Image(systemName: Symbol.search)
                .plateFont(.detail)
                .foregroundStyle(.inkSecondary)
                .accessibilityHidden(true)
            TextField(prompt, text: $text)
                .plateFont(.body)
                .focused($isTyping)
                .autocorrectionDisabled()
                .submitLabel(.search)
            if !text.isEmpty {
                Button("Clear Search", systemImage: Symbol.close) { text = "" }
                    .labelStyle(.iconOnly)
                    .plateFont(.detailStrong)
                    .foregroundStyle(.inkSecondary)
                    .frame(width: PlateMetrics.target, height: PlateMetrics.target)
            }
        }
        .padding(.leading, Spacing.l)
        .padding(.trailing, text.isEmpty ? Spacing.l : 0)
        .frame(maxWidth: .infinity, minHeight: PlateMetrics.action)
        .background(.quietFill, in: .capsule)
        .contentShape(.capsule)
        .onTapGesture { isTyping = true }
    }
}

#Preview {
    @Previewable @State var text = ""
    ScrollView {
        PlateGrid {
            ForEach(FoodModel.mocks) { food in
                let item = food.quickAddItem(lastLoggedIn: [])
                FoodLibraryPlate(
                    name: food.name,
                    detail: food.brandName,
                    isFavourite: food.id == "ing-1",
                    nutrients: item.nutrients,
                    amount: AmountFigure.text(of: item),
                    onOpen: { },
                    onLog: { }
                )
            }
        }
        .padding(PlateMetrics.gap)
    }
    .background(Color.canvas)
    .footCard { LibrarySearchField(prompt: "Search your foods", text: $text) }
}
