//
//  NutritionLibraryPickerView.swift
//  Compound
//
//  Created by Andrew Coyle on 13/10/2025.
//

import SwiftUI

struct NutritionLibraryPickerDelegate {
    /// The way of adding food to open on.
    var opensOn: NutritionPickerMode
    /// The plate as it stands, read fresh each time.
    var plate: () -> [MealItemModel]
    /// When the plate is eaten.
    var plateDate: Date?
    var onPick: (MealItemModel) -> Void
    /// Takes a food off the plate again.
    var onTakeOff: (MealItemModel) -> Void = { _ in }
    /// A food found by its barcode, for the plate to take at its usual amount.
    var onFoodScanned: (FoodModel) -> Void = { _ in }
    /// Logs the plate as it stands and closes the logger, from here or from an amount screen.
    var onLog: () -> Void = {}
    /// Called once the picker has gone, however it was closed.
    var onDidDismiss: () -> Void = {}
}

struct NutritionLibraryPickerView<
    BarcodeScanner: View,
    FoodQuickAdd: View,
    FoodLibrary: View
>: View {

    @State var presenter: NutritionLibraryPickerPresenter

    var delegate: NutritionLibraryPickerDelegate

    @ViewBuilder var barcodeScanner: (BarcodeScannerDelegate) -> BarcodeScanner
    @ViewBuilder var foodQuickAdd: (FoodItemQuickAddDelegate) -> FoodQuickAdd
    @ViewBuilder var foodLibrary: (FoodLibraryDelegate) -> FoodLibrary

    var body: some View {
        // The modifiers on `picker` reach each mode's content separately (its Group is rebuilt per
        // mode), so the screen's own Appear and Disappear sit on a wrapper that persists across them.
        ZStack { picker }
            .onAppear { presenter.onViewAppear() }
            .onDisappear { presenter.onViewDisappear() }
    }

    @ViewBuilder private var picker: some View {
        // Read on every render, so that the count, the plates' checks and Log follow what is added.
        let plate = delegate.plate()
        Group {
            switch presenter.mode {
#if !targetEnvironment(macCatalyst)
            case .barcode:
                barcodeScanner(BarcodeScannerDelegate(onFoodFound: { food in
                    presenter.onFoodScanned(food, delegate: delegate)
                }, onJustCalories: { presenter.onModePressed(.quickAdd) }, isEmbedded: true))
#endif
            case .quickAdd:
                foodQuickAdd(FoodItemQuickAddDelegate(
                    plate: plate,
                    plateDate: delegate.plateDate,
                    onPick: delegate.onPick,
                    onLog: delegate.onLog
                ))
            case .library:
                foodLibrary(
                    FoodLibraryDelegate(
                        plate: plate,
                        plateDate: delegate.plateDate,
                        onPick: delegate.onPick,
                        onTakeOff: delegate.onTakeOff,
                        onLog: delegate.onLog
                    )
                )
            }
        }
        .navigationTitle("Add Item")
        // A count, not a control: as a toolbar item it drew as a greyed-out button.
        .navigationSubtitle(Text("\(plate.count) on plate"))
        .toolbarTitleDisplayMode(.inlineLarge)
        .safeAreaBar(edge: .top) {
            modeChips
        }
        .toolbar {
            // Picks land on the plate as they are made, so there is nothing to cancel: Close goes
            // back to the plate to review it.
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close) {
                    presenter.dismissScreen()
                }
            }
        }
        // Log logs the plate without going back to it first. Pinned to the bottom rather than in
        // the toolbar, which search hides while it is active — right when "+" has just added.
        // Quick Add has its own, which logs what is typed there too, and the Library's is under its search.
        .modifier(PickerFoot(isShown: !plate.isEmpty && presenter.mode != .quickAdd && presenter.mode != .library, onLog: delegate.onLog))
    }

    /// One chip per mode, in the pinned bar's `BarChip` style that the exercise picker's filter
    /// bar uses. They were content `Chip`s, a third the height of every other chip bar's.
    private var modeChips: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: Spacing.s) {
                    ForEach(NutritionPickerMode.allCases) { mode in
                        let isOpen = mode == presenter.mode
                        Button {
                            presenter.onModePressed(mode)
                        } label: {
                            BarChip(title: mode.title, systemImage: mode.systemName, isActive: isOpen)
                        }
                        .buttonStyle(.platePress)
                        .accessibilityAddTraits(isOpen ? .isSelected : [])
                        .id(mode)
                    }
                }
                .padding(.horizontal, Spacing.l)
                .padding(.bottom, Spacing.s)
            }
            .scrollIndicators(.hidden)
            // The bar is rebuilt with each mode's content and starts from the leading edge again,
            // which left a chosen mode past the edge scrolled out of sight.
            .onAppear { proxy.scrollTo(presenter.mode, anchor: .center) }
            .onChange(of: presenter.mode) { _, mode in
                withReducedMotionAnimation(.standard) { proxy.scrollTo(mode, anchor: .center) }
            }
        }
    }

}

private struct PickerFoot: ViewModifier {
    let isShown: Bool
    let onLog: () -> Void

    func body(content: Content) -> some View {
        if isShown {
            content.footAction(String(localized: "Log"), action: onLog)
        } else {
            content
        }
    }
}

extension CoreBuilder {
    private func nutritionLibraryPickerPresenter(router: AnyRouter, opensOn: NutritionPickerMode) -> NutritionLibraryPickerPresenter {
        NutritionLibraryPickerPresenter(
            interactor: interactor,
            router: CoreRouter(router: router, builder: self),
            mode: opensOn
        )
    }

    func nutritionLibraryPickerView(router: AnyRouter, delegate: NutritionLibraryPickerDelegate) -> some View {
#if !targetEnvironment(macCatalyst)
        NutritionLibraryPickerView(
            presenter: nutritionLibraryPickerPresenter(router: router, opensOn: delegate.opensOn),
            delegate: delegate,
            barcodeScanner: { scannerDelegate in
                self.barcodeScannerView(router: router, delegate: scannerDelegate)
            },
            foodQuickAdd: { quickAddDelegate in
                self.foodItemQuickAddView(router: router, delegate: quickAddDelegate)
            },
            foodLibrary: { foodLibraryDelegate in
                self.foodLibraryView(router: router, delegate: foodLibraryDelegate)
            }
        )
        #else
        NutritionLibraryPickerView(
            presenter: nutritionLibraryPickerPresenter(router: router, opensOn: delegate.opensOn),
            delegate: delegate,
            barcodeScanner: { _ in
                EmptyView()
            },
            foodQuickAdd: { quickAddDelegate in
                self.foodItemQuickAddView(router: router, delegate: quickAddDelegate)
            },
            foodLibrary: { foodLibraryDelegate in
                self.foodLibraryView(router: router, delegate: foodLibraryDelegate)
            }
        )

        #endif
    }
}

extension CoreRouter {
    func showNutritionLibraryPickerView(delegate: NutritionLibraryPickerDelegate) {
        router.showScreen(.sheet, onDidDismiss: delegate.onDidDismiss) { router in
            builder.nutritionLibraryPickerView(router: router, delegate: delegate)
        }
    }
}

#Preview {
    @Previewable @State var items: [MealItemModel] = MealItemModel.mocks
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    let delegate = NutritionLibraryPickerDelegate(
        opensOn: .library,
        plate: { items },
        onPick: { items = Tray.put($0, on: items) },
        onTakeOff: { items = Tray.without(items, $0.foodKey) }
    )
    RouterView { router in
        builder.nutritionLibraryPickerView(router: router, delegate: delegate)
    }

}
