//
//  FoodLibraryPlate.swift
//  Compound
//

import SwiftUI

/// A food or a recipe of one's own: what it comes to, and a + that logs that much of it, or puts it on the
/// meal being logged. The rest of the plate opens it.
struct FoodLibraryPlate: View {
    /// Which figures to show: the food log's settings choose them while a meal is logged.
    struct Shows {
        var calories = true
        var macros = true
        var amount = true
        var picture = true
    }

    /// What a long press on one offers. Each is `nil` where it can't be done.
    struct Actions {
        var onEdit: (() -> Void)?
        var onFavourite: (() -> Void)?
        var onDelete: (() -> Void)?
    }

    let name: String
    var detail: String?
    var isFavourite = false
    /// What the figures are for, and what the + logs.
    let nutrients: NutrientMap
    let amount: String
    /// Whether it is on the meal being logged, or `nil` where the + logs at once.
    var isOnPlate: Bool?
    var shows = Shows()
    var picture: FoodPicture?
    /// A recipe's picture, or `nil` for a food.
    var recipe: RecipePicture?
    /// The food's calories aren't known and can be filled in, which is then what opening it does. Logged
    /// without them it would count for nothing, so there is no +.
    var asksForCalories = false
    var actions = Actions()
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
            .overlay(alignment: .bottomTrailing) { if !asksForCalories { add } }
            .accessibilityElement(children: .contain)
            .contentShape(.contextMenuPreview, .rect(cornerRadius: Radius.xl, style: .continuous))
            .contextMenu { menu }
    }

    /// With nothing in it, a long press does nothing.
    @ViewBuilder
    private var menu: some View {
        if let onEdit = actions.onEdit {
            Button("Edit", systemImage: Symbol.edit, action: onEdit)
        }
        if let onFavourite = actions.onFavourite {
            Button(
                isFavourite ? "Remove from favorites" : "Add to favorites",
                systemImage: isFavourite ? Symbol.favoriteOn : Symbol.favorite,
                action: onFavourite
            )
        }
        if let onDelete = actions.onDelete {
            Button("Delete", systemImage: Symbol.delete, role: .destructive, action: onDelete)
        }
    }

    private var face: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            HStack(alignment: .top, spacing: Spacing.xs) {
                Text(verbatim: name).plateFont(.plateTitle).lineLimit(3).minimumScaleFactor(0.8).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if isFavourite {
                    Image(systemName: Symbol.favoriteOn)
                        .plateFont(.note)
                        .foregroundStyle(.inkSecondary)
                        .accessibilityLabel("Favorite")
                }
                if shows.picture { FoodArt(name: name, picked: picture, recipe: recipe) }
            }
            if let detail {
                Text(verbatim: detail).plateFont(.note).foregroundStyle(.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: Spacing.s)
            if asksForCalories {
                Text("Add Calories")
                    .plateFont(.detailStrong)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .padding(.horizontal, Spacing.m)
                    .padding(.vertical, Spacing.s)
                    .background(.quietFill, in: .capsule)
            } else if shows.calories {
                Figure(nutrients[.calories].map(NutrientLine.whole) ?? "?", unit: "kcal", font: .figure)
                    .padding(.trailing, PlateMetrics.target)
            }
            if shows.amount, !asksForCalories {
                (shows.calories ? Text("in \(amount)") : Text(verbatim: amount))
                    .plateFont(.note)
                    .foregroundStyle(.inkSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .padding(.trailing, PlateMetrics.target)
            }
            EnergyBar(shares: shares).opacity(shows.macros && shares.count == 3 ? 1 : 0).padding(.top, Spacing.s)
        }
        .multilineTextAlignment(.leading)
        .padding(PlateMetrics.padding)
        .frame(maxWidth: .infinity, minHeight: PlateMetrics.height, maxHeight: .infinity, alignment: .topLeading)
        .plateSurface(isRinged: isOnPlate == true)
        .accessibilityElement(children: .combine)
    }

    private var add: some View {
        Button(action: onLog) {
            Image(systemName: isOnPlate == true ? Symbol.selected : Symbol.add)
                .plateFont(.detailStrong)
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(isOnPlate == true ? Color.onAccent : .inkPrimary)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .frame(width: PlateMetrics.stepCircle, height: PlateMetrics.stepCircle)
                .background(isOnPlate == true ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.quietFill), in: .circle)
                .reducedMotionAnimation(.plate, value: isOnPlate)
                .frame(width: PlateMetrics.target, height: PlateMetrics.target)
                .contentShape(.rect)
        }
        .buttonStyle(.platePress)
        .padding(.trailing, Spacing.s)
        .padding(.bottom, Spacing.xl)
        .accessibilityLabel(addLabel)
    }

    private var addLabel: Text {
        switch isOnPlate {
        case nil: Text("Log \(name), \(amount)")
        case false?: Text("Add \(name) to the plate, \(amount)")
        case true?: Text("Take \(name) off the plate")
        }
    }
}

extension FoodLibraryPlate.Shows {
    init(_ settings: FoodLogSettings) {
        self.init(
            calories: settings.showCaloriesInLogger,
            macros: settings.showMacrosInLogger,
            amount: settings.showPortionInLogger,
            picture: settings.showFoodImageInLogger
        )
    }
}

/// The search field in a library's foot, with whatever else finds what is looked for beside it.
struct LibrarySearchField: View {
    let prompt: LocalizedStringKey
    @Binding var text: String

    @FocusState private var isTyping: Bool
    @Environment(\.foldedFootHeight) private var foldedHeight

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
        .frame(maxWidth: .infinity, minHeight: foldedHeight ?? PlateMetrics.action)
        // Folded, the row beside the tab is the field.
        .background(foldedHeight == nil ? Color.quietFill : .clear, in: .capsule)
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
                    actions: FoodLibraryPlate.Actions(onEdit: { }, onFavourite: { }, onDelete: { }),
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
