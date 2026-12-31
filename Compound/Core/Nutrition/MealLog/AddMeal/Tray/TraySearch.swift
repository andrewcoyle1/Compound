//
//  TraySearch.swift
//  Compound
//

import SwiftUI

/// Foods that match what is typed, the user's own first, or an estimate of a meal in their own words.
/// Before anything is typed, what was eaten lately.
struct TraySearch: View {
    let presenter: AddMealPresenter

    private var search: FoodSearch { presenter.search }

    var body: some View {
        if search.query.isEmpty {
            let recent = presenter.offers.recent
            if recent.isEmpty {
                note("Type a food to find it, or a whole meal to have it estimated.")
            } else {
                section("Recent", isOnPlate: false) { plates(recent.map(\.pick)) }
            }
        } else {
            let own = search.ownResults
            if !own.isEmpty {
                section("Yours", isOnPlate: false) { plates(own) }
            }
            if search.searchesOnline {
                online(hasOwn: !own.isEmpty)
            } else if own.isEmpty {
                nothingFound
            }
            section("Not Listed?") { estimate }
            others
        }
    }

    @ViewBuilder
    private func online(hasOwn: Bool) -> some View {
        if search.isSearching {
            section("Open Food Facts") { waiting("Searching…") }
        } else if search.searchFailedOffline {
            section("Open Food Facts") { problem("You're offline. Showing your library only.") }
        } else if search.searchFailed {
            section("Open Food Facts") {
                problem("Couldn't search right now")
                Button("Try Again") { search.onTextChanged() }.buttonStyle(.plateQuiet)
            }
        } else if !search.onlineResults.isEmpty {
            section("Open Food Facts", isOnPlate: false) { plates(search.onlineResults) }
        } else if !hasOwn {
            nothingFound
        }
    }

    private var nothingFound: some View {
        Text("No results for “\(search.query)”")
            .plateFont(.detail)
            .foregroundStyle(.inkSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var estimate: some View {
        switch presenter.wordsEstimate.state {
        case .asking:
            HStack(spacing: Spacing.s) {
                MarkLoader(style: .eaten)
                Text("Analyzing meal…").plateFont(.detail).foregroundStyle(.inkSecondary)
            }
        case .offline:
            estimateButton
            problem("You're offline. Connect to the internet to estimate a meal.")
        case .failed:
            estimateButton
            problem("Couldn't work out the foods in that description. Try naming each food and its amount, then try again.")
        case .found(0):
            estimateButton
            problem("No foods recognized. Try naming each food and its amount.")
        case .idle, .found:
            estimateButton
        }
    }

    private var estimateButton: some View {
        Button {
            Task { await presenter.onEstimateWordsPressed() }
        } label: {
            HStack(spacing: Spacing.m) {
                Image(systemName: Symbol.coach).plateFont(.title)
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text("Estimate “\(search.query)”").plateFont(.detailStrong).lineLimit(2)
                    Text("Your words are sent to Google's AI service and aren't stored by Compound.")
                        .plateFont(.note)
                        .foregroundStyle(.inkSecondary)
                }
                Spacer(minLength: 0)
            }
            .multilineTextAlignment(.leading)
            .contentShape(.rect)
        }
        .buttonStyle(.platePress)
    }

    /// The other ways to a food that isn't there.
    private var others: some View {
        PlateGrid {
            SheetTile(
                title: "Take a Photo",
                detail: String(localized: "of your plate"),
                symbol: Symbol.camera,
                action: presenter.onPhotographPressed
            )
            SheetTile(
                title: "Create a Food",
                detail: String(localized: "if you know the figures"),
                symbol: Symbol.food,
                action: presenter.onCreateFoodPressed
            )
            SheetTile(
                title: "Just Calories",
                detail: String(localized: "one number, done"),
                symbol: Symbol.calories,
                action: presenter.onJustCaloriesPressed
            )
        }
    }

    // MARK: - Pieces

    /// `isOnPlate` lays words and buttons on a plate. Foods are plates of their own.
    private func section<Rows: View>(
        _ title: LocalizedStringKey,
        isOnPlate: Bool = true,
        @ViewBuilder rows: () -> Rows
    ) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text(title).plateFont(.title).accessibilityAddTraits(.isHeader)
            if isOnPlate {
                VStack(alignment: .leading, spacing: Spacing.m) { rows() }
                    .padding(Spacing.l)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .plateSurface()
            } else {
                rows()
            }
        }
    }

    private func plates(_ picks: [RecentPick]) -> some View {
        PlateGrid {
            ForEach(picks, id: \.foodKey) { plate($0) }
        }
    }

    /// The same plate as in Your Foods, whose + puts the food on the meal.
    private func plate(_ pick: RecentPick) -> some View {
        let item = presenter.item(of: pick)
        let plated = presenter.onPlate(item)
        return FoodLibraryPlate(
            name: item.displayName,
            detail: pick.maker,
            nutrients: (plated ?? item).nutrients,
            amount: AmountFigure.text(of: plated ?? item),
            isOnPlate: plated != nil,
            shows: FoodLibraryPlate.Shows(presenter.settings),
            picture: pick.picture,
            imageUrl: pick.imageURL,
            onOpen: { presenter.onResultPressed(pick) },
            onLog: { presenter.onResultPressed(pick) }
        )
    }

    private func waiting(_ text: LocalizedStringKey) -> some View {
        HStack(spacing: Spacing.s) {
            ProgressView()
            Text(text).plateFont(.detail).foregroundStyle(.inkSecondary)
        }
    }

    private func problem(_ text: LocalizedStringKey) -> some View {
        Text(text).plateFont(.detail).foregroundStyle(.inkSecondary)
    }

    private func note(_ text: LocalizedStringKey) -> some View {
        problem(text).frame(maxWidth: .infinity, alignment: .leading)
    }
}

private extension RecentPick {
    /// Who makes it, which tells two results of the same name apart.
    var maker: String? {
        guard case .food(let food) = self else { return nil }
        return food.brandName
    }

    var imageURL: String? {
        switch self {
        case .food(let food): return food.imageURL
        case .recipe(let recipe): return recipe.imageURL
        }
    }
}
