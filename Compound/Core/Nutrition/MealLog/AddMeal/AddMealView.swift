//
//  AddMealView.swift
//  Compound
//
//  Created by Andrew Coyle on 13/10/2025.
//

import PhotosUI
import SwiftUI

/// The way of adding food the meal logger opens straight on, in place of its tiles.
enum AddMealStart: Equatable {
    case barcode
    case photo
    case search
    /// A photo that waited for a signal.
    case kept(KeptMealPhoto)
}

struct AddMealDelegate {
    let mealLog: MealLogModel
    var opensOn: AddMealStart?
    /// Called with the meal's id once it is logged, just before the logger closes.
    var onLogged: ((String) -> Void)?
    /// Picks foods for something else, a meal that is already logged, in place of logging one. Nothing is
    /// saved here, and the draft of another meal is left alone.
    var onPicked: (([MealItemModel]) -> Void)?
    /// Called as the logger goes, or something opens over it.
    var onGone: (() -> Void)?
}

/// Builds a meal and logs it: whole meals the user has had before, then foods, all on one screen over what
/// the day would have left.
struct AddMealView<Scanner: View>: View {

    @State var presenter: AddMealPresenter
    let delegate: AddMealDelegate
    @ViewBuilder let scanner: (BarcodeScannerDelegate) -> Scanner

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @FocusState private var isTyping: Bool
    @State private var pickedPhoto: PhotosPickerItem?
    /// Where the amount being changed was tapped.
    @State private var amountStart: CGPoint?

    private var isSearching: Bool { isTyping || !presenter.search.text.isEmpty }

    /// What the foot holds, so that the card springs to each one's height.
    private enum Phase: Equatable { case tray, search, amount, check, camera(readsLabel: Bool) }

    /// The foods being checked stay in view while another photo is taken.
    private var isOnCheck: Bool { presenter.isChecking && presenter.check != nil && presenter.editing == nil }

    private var title: Text {
        guard isOnCheck else { return Text(verbatim: presenter.mealName.title) }
        return presenter.check?.photo == nil ? Text("From Your Words") : Text("From Your Photo")
    }

    private var subtitle: Text {
        let count = presenter.check?.guessCount ?? 0
        return isOnCheck && count > 0 ? Text("\(count) guesses to check") : Text(verbatim: "")
    }

    private var phase: Phase {
        if presenter.editing != nil { return .amount }
        if presenter.camera != nil { return .camera(readsLabel: presenter.isReadingLabel) }
        if isOnCheck { return .check }
        return isSearching ? .search : .tray
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                if phase == .search {
                    TraySearch(presenter: presenter)
                } else if isOnCheck, let check = presenter.check {
                    EstimateStage(presenter: presenter, check: check)
                } else {
                    offered
                }
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
            .frame(maxWidth: ContentWidth.readable)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background(Color.canvas)
        .navigationTitle(title)
        .navigationSubtitle(subtitle)
        .toolbarTitleDisplayMode(.inlineLarge)
        .toolbar { toolbarContent }
        .footCard(phase: phase) { foot }
        .modifier(AddMealSheets(presenter: presenter, pickedPhoto: $pickedPhoto))
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
        .onChange(of: presenter.offersKey) { presenter.refreshOffers() }
        .onChange(of: presenter.search.text) { presenter.onSearchTextChanged() }
        .onChange(of: presenter.searchRequests) { isTyping = true }
        .onChange(of: presenter.searchEnds) { isTyping = false }
        .onChange(of: presenter.camera) { _, camera in if camera != nil { isTyping = false } }
    }

    @ViewBuilder
    private var foot: some View {
        if let edit = presenter.editing, presenter.isAmountOfScan {
            ScannedAmountFoot(presenter: presenter, edit: edit)
                .id(edit.key)
                .transition(.opacity)
        } else if let edit = presenter.editing {
            AmountFoot(presenter: presenter, edit: edit, start: amountStart)
                .id(edit.key)
                .transition(.opacity)
        } else if let camera = presenter.camera {
            CameraFoot(presenter: presenter, camera: camera, scanner: scanner)
                .transition(.opacity)
        } else if phase == .check {
            EstimateFoot(presenter: presenter)
                .transition(.opacity)
        } else {
            TrayFoot(presenter: presenter, isTyping: $isTyping, isSearching: isSearching)
                .transition(.opacity)
        }
    }

    // MARK: - What there is to pick

    @ViewBuilder
    private var offered: some View {
        if dynamicTypeSize.isAccessibilitySize, presenter.showsMacros {
            TrayMeters(presenter: presenter).padding(PlateMetrics.padding).plateSurface()
        }
        if let check = presenter.check {
            EstimateCard(check: check, onOpen: presenter.onCheckPressed)
        }
        let brought = presenter.broughtTiles
        if !brought.isEmpty {
            section("Added") { tiles(brought) }
        }
        let meals = presenter.offers.usualMeals
        if !meals.isEmpty {
            section(presenter.mealName.usualTitle) { usualMeals(meals) }
        }
        let usual = presenter.usualTiles
        if !usual.isEmpty {
            section(meals.isEmpty ? "Pick Foods" : "Or Pick Foods") { tiles(usual, after: meals.count) }
        }
        let lately = presenter.latelyTiles
        if !lately.isEmpty {
            section("Eaten Lately") { tiles(lately, after: meals.count + usual.count) }
        }
        if presenter.isNew {
            VStack(alignment: .leading, spacing: Spacing.s) {
                EmptyDish().frame(maxWidth: .infinity).padding(.vertical, Spacing.l)
                Text("What did you eat?").plateFont(.footFigure).accessibilityAddTraits(.isHeader)
                Text("Search, scan a barcode, photograph it or describe it. What you eat often shows up here to add with one tap.")
                    .plateFont(.body)
                    .foregroundStyle(.inkSecondary)
            }
        }
    }

    private func section<Content: View>(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text(title).plateFont(.title).accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private func usualMeals(_ meals: [Tray.UsualMeal]) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: PlateMetrics.gap) {
                ForEach(Array(meals.enumerated()), id: \.element.id) { index, meal in
                    UsualMealPlate(
                        meal: meal,
                        isOn: presenter.isTaken(meal),
                        showsCalories: presenter.settings.showCaloriesInLogger,
                        showsMacros: presenter.settings.showMacrosInLogger
                    ) {
                        presenter.onUsualMealPressed(meal)
                    }
                    .settles(index)
                }
            }
            // As tall as the tallest of them.
            .fixedSize(horizontal: false, vertical: true)
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }

    private func tiles(_ items: [MealItemModel], after: Int = 0) -> some View {
        PlateGrid {
            ForEach(Array(items.enumerated()), id: \.element.foodKey) { index, item in
                let plated = presenter.onPlate(item)
                FoodTile(
                    item: plated ?? item,
                    isOn: plated != nil,
                    delay: Double(presenter.dealt.firstIndex(of: item.foodKey) ?? 0) * TrayMetrics.deal,
                    showsCalories: presenter.settings.showCaloriesInLogger,
                    showsAmount: presenter.settings.showPortionInLogger,
                    showsPicture: presenter.settings.showFoodImageInLogger,
                    picture: presenter.picture(of: item),
                    recipe: presenter.recipePicture(of: item),
                    onToggle: { presenter.onTilePressed(item) },
                    onNudge: { presenter.onNudged(item, isUp: $0) },
                    onEdit: { center in
                        amountStart = center
                        presenter.onAmountPressed(item)
                    }
                )
                .settles(after + index)
            }
        }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        if isOnCheck {
            ToolbarItem(placement: .topBarLeading) {
                Button("The Whole Plate", systemImage: Symbol.back, action: presenter.onCheckClosed)
            }
        }
        // Foods for a logged meal are eaten when it was.
        if !presenter.isPicking {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    presenter.onEditMealTimePressed()
                } label: {
                    Text(presenter.mealLog.date, format: .dateTime.hour().minute())
                }
                .accessibilityLabel("Meal time")
                .accessibilityValue(Text(presenter.mealLog.date, format: .dateTime.day().month().hour().minute()))
                .accessibilityHint("Changes when this meal was eaten")
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button("Library", systemImage: Symbol.library) { presenter.onPickerPressed(.library) }
                Button("Quick Add", systemImage: Symbol.calories) { presenter.onPickerPressed(.quickAdd) }
                Button("All Nutrients", systemImage: Symbol.nutrition) { presenter.isShowingNutrients = true }
            } label: {
                Image(systemName: Symbol.more)
            }
            .accessibilityLabel("More")
        }
        ToolbarSpacer(.fixed, placement: .topBarTrailing)
        ToolbarItem(placement: .topBarTrailing) {
            Button(role: .close) { presenter.onClosePressed() }
        }
    }
}

private extension MealName {
    var usualTitle: LocalizedStringKey {
        switch self {
        case .breakfast: return "Your Breakfasts"
        case .lunch: return "Your Lunches"
        case .dinner: return "Your Dinners"
        case .snack: return "Your Snacks"
        }
    }
}

extension CoreBuilder {
    func addMealView(router: AnyRouter, delegate: AddMealDelegate) -> some View {
        AddMealView(
            presenter: AddMealPresenter(
                interactor: interactor,
                router: CoreRouter(
                    router: router,
                    builder: self
                ),
                delegate: delegate
            ),
            delegate: delegate,
            scanner: { self.barcodeScannerView(router: router, delegate: $0) }
        )
    }
}

extension CoreRouter {
    func showAddMealView(delegate: AddMealDelegate) {
        router.showScreen(.fullScreenCover) { router in
            builder.addMealView(router: router, delegate: delegate)
        }
    }
}

#Preview("With Food") {
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    RouterView { router in
        builder.addMealView(router: router, delegate: AddMealDelegate(mealLog: MealLogModel.mock))
    }
}

#Preview("Empty") {
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    let meal = MealLogModel(authorId: "user-1", dayKey: Date().dayKey, date: Date(), items: [])
    RouterView { router in
        builder.addMealView(router: router, delegate: AddMealDelegate(mealLog: meal))
    }
}
