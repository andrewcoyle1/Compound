//
//  FoodsView.swift
//  Compound
//
//  Created by Andrew Coyle on 02/10/2025.
//

import SwiftUI

/// The user's own foods, each a tap from being logged at the amount it usually is.
struct FoodsView<Scanner: View>: View {

    @State var presenter: FoodsPresenter
    @ViewBuilder let scanner: (BarcodeScannerDelegate) -> Scanner

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                if presenter.isEmpty { nothingYet } else { foods }
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
            .frame(maxWidth: ContentWidth.readable)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .foregroundStyle(.inkPrimary)
        .background(Color.canvas)
        .navigationTitle("Your Foods")
        .toolbarTitleDisplayMode(.inlineLarge)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("New Food", systemImage: Symbol.add, action: presenter.onCreatePressed)
            }
        }
        .modifier(FoodsFoot(presenter: presenter, scanner: scanner))
        .modifier(FoodsFigures(presenter: presenter))
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
        .onChange(of: presenter.mealCount) { presenter.refreshLogged() }
        .onChange(of: presenter.filter) { presenter.onFilterChanged() }
    }

    // MARK: - The foods

    @ViewBuilder
    private var foods: some View {
        SegmentPills(options: FoodsPresenter.Filter.allCases, selection: $presenter.filter, title: \.title)
        let entries = presenter.entries
        if entries.isEmpty {
            Text(verbatim: nothingFound).plateFont(.body).foregroundStyle(.inkSecondary)
        }
        PlateGrid {
            ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                FoodLibraryPlate(
                    name: entry.food.name,
                    detail: entry.food.brandName,
                    isFavourite: entry.isFavourite,
                    nutrients: entry.item.nutrients,
                    amount: AmountFigure.text(of: entry.item),
                    picture: entry.food.chosenPicture,
                    asksForCalories: entry.asksForCalories,
                    actions: presenter.actions(for: entry),
                    onOpen: { presenter.onEntryPressed(entry) },
                    onLog: { presenter.onLogPressed(entry) }
                )
                .settles(index)
            }
            AddPlate(title: String(localized: "New Food"), action: presenter.onCreatePressed)
                .settles(entries.count)
        }
        .reducedMotionAnimation(.plate, value: entries.map(\.id))
    }

    private var nothingFound: String {
        if !presenter.searchText.isEmpty { return String(localized: "None of your foods match that.") }
        return presenter.filter == .favourites
            ? String(localized: "Open a food and tap its star to keep it here.")
            : String(localized: "What you log most often shows up here.")
    }

    // MARK: - None yet

    private var nothingYet: some View {
        VStack(alignment: .leading, spacing: Spacing.l) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("Nothing here yet").plateFont(.title).accessibilityAddTraits(.isHeader)
                Text("Add what you eat often and the app can’t find: a bakery’s bread, a homemade mix.")
                    .plateFont(.body)
                    .foregroundStyle(.inkSecondary)
            }
            VStack(spacing: PlateMetrics.gap) {
#if !targetEnvironment(macCatalyst)
                AddPlate(title: String(localized: "Photograph a Label"), symbol: Symbol.camera, action: presenter.onPhotographLabelPressed)
                    .settles(0)
                AddPlate(title: String(localized: "Scan a Barcode"), symbol: Symbol.barcode, action: presenter.onScanPressed)
                    .settles(1)
#endif
                AddPlate(title: String(localized: "Type It In"), symbol: Symbol.keypad, action: presenter.onCreatePressed)
                    .settles(2)
            }
        }
    }
}

/// Filling in a food that was saved without its figures.
private struct FoodsFigures: ViewModifier {
    @Bindable var presenter: FoodsPresenter

    func body(content: Content) -> some View {
        content.sheet(isPresented: $presenter.isAddingFigures, onDismiss: onDismiss) {
            if let figures = presenter.figures {
                FoodFiguresSheet(
                    title: String(localized: "Add Calories"),
                    figures: figures,
                    labelNote: presenter.labelNote,
                    canSave: presenter.canSaveFigures,
                    onPress: presenter.onFigurePressed,
                    onType: presenter.onFigureTyped,
                    onReadLabel: readLabel,
                    onSave: presenter.onSaveFiguresPressed,
                    footer: {
                        Text("Older meals keep what they were logged with.").plateFont(.body).foregroundStyle(.inkSecondary)
                    }
                )
            }
        }
    }

    private var readLabel: (() -> Void)? {
        #if targetEnvironment(macCatalyst)
        return nil
        #else
        return presenter.onReadLabelPressed
        #endif
    }

    private func onDismiss() {
        #if !targetEnvironment(macCatalyst)
        presenter.onFiguresDismissed()
        #endif
    }
}

/// Finding one takes a library to look in.
private struct FoodsFoot<Scanner: View>: ViewModifier {
    @Bindable var presenter: FoodsPresenter
    @ViewBuilder let scanner: (BarcodeScannerDelegate) -> Scanner

    func body(content: Content) -> some View {
        if presenter.isEmpty, presenter.scan == nil {
            content
        } else {
            content
                .footCard(phase: presenter.scan != nil, foldsBesideTab: true, staysWhole: presenter.scan != nil) {
                    if let scan = presenter.scan {
                        scanner(scan).transition(.opacity)
                    } else {
                        search.transition(.opacity)
                    }
                }
                // The camera goes down to the screen's edge.
                .toolbarVisibility(presenter.scan == nil ? .automatic : .hidden, for: .tabBar)
        }
    }

    private var search: some View {
        HStack(spacing: Spacing.s) {
            LibrarySearchField(prompt: "Search your foods", text: $presenter.searchText)
#if !targetEnvironment(macCatalyst)
            Button("Scan Barcode", systemImage: Symbol.barcode, action: presenter.onScanPressed)
                .buttonStyle(.plateRound)
                .insetWhenFolded()
#endif
        }
    }
}

extension CoreBuilder {
    func foodsView(router: AnyRouter) -> some View {
        FoodsView(
            presenter: FoodsPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            scanner: { self.barcodeScannerView(router: router, delegate: $0) }
        )
    }
}

extension CoreRouter {
    func showFoodsView() {
        router.showScreen(.push) { router in
            builder.foodsView(router: router)
        }
    }
}

#Preview("Foods") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.foodsView(router: router)
    }
}
