//
//  CreateFoodView.swift
//  Compound
//
//  Created by Andrew Coyle on 27/09/2025.
//

import SwiftUI

struct CreateFoodDelegate {
    var name = ""
    var brandName = ""
    /// What a photographed label said, to be checked.
    var label: FoodModel?
    /// The barcode this food is being made for.
    var barcode: String?
    /// A saved food of the user's own, to be changed instead of making a new one.
    var editing: FoodModel?
    /// Where the food goes once it is saved: a plate, or its amount. This screen has closed by then.
    var onSaved: ((FoodModel) -> Void)?
    /// Called once it has gone, saved or not, for something that opens after it.
    var onDidDismiss: (() -> Void)?
}

/// A food copied off its label: photograph it, or tap each figure and type.
struct CreateFoodView<Scanner: View>: View {

    @State var presenter: CreateFoodPresenter
    @ViewBuilder let scanner: (BarcodeScannerDelegate) -> Scanner

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @FocusState private var isWriting: Bool

    private let barcodes = BarcodeGenerator()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlateMetrics.gap) {
                label.settles(0)
                names.settles(1)
                basis.settles(2)
                if presenter.isEditing || presenter.draft.basis == .portion { portion.settles(3) }
                figures.settles(3)
                others.settles(4)
                if presenter.isEditing { reach.settles(5) }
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
        .navigationTitle(presenter.isEditing ? "Edit Food" : "New Food")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close) { presenter.onCancelPressed() }
            }
        }
        .footCard(phase: phase) { foot }
        .reducedMotionAnimation(.plate, value: presenter.draft.basis)
        .interactiveDismissDisabled(presenter.hasUnsavedChanges || presenter.scan != nil)
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
        .onChange(of: isWriting) { if isWriting { presenter.onStopTypingPressed() } }
        .onChange(of: presenter.typing != nil) { _, isTyping in if isTyping { isWriting = false } }
        .onChange(of: presenter.scan != nil) { _, isScanning in if isScanning { isWriting = false } }
        .onChange(of: presenter.draft.basis) { presenter.onBasisChanged() }
        .sheet(isPresented: $presenter.isChoosingPicture) {
            FoodPictureSheet(
                chosen: presenter.shownPicture,
                canClear: presenter.draft.picture != nil,
                onChoose: presenter.onPicturePicked,
                onClear: presenter.onPictureCleared
            )
        }
        .sheet(isPresented: $presenter.isShowingMore) { MoreNutrientsSheet(nutrients: $presenter.draft.nutrients, amount: presenter.draft.basisAmount) }
    }

    // MARK: - The label

    @ViewBuilder
    private var label: some View {
        if presenter.isFromLabel {
            Text("From the label. Check how much its figures are for, and tap any we misread.")
                .plateFont(.body)
                .foregroundStyle(.inkSecondary)
                .padding(.vertical, Spacing.xs)
        } else {
#if !targetEnvironment(macCatalyst)
            Button(action: presenter.onPhotographLabelPressed) {
                HStack(spacing: Spacing.m) {
                    Image(systemName: Symbol.camera).plateFont(.title)
                    VStack(alignment: .leading, spacing: Spacing.xxs) {
                        Text("Photograph the Label").plateFont(.plateTitle)
                        Text("Fills in everything below").plateFont(.note).foregroundStyle(.inkSecondary)
                    }
                    Spacer(minLength: 0)
                }
                .multilineTextAlignment(.leading)
                .padding(PlateMetrics.padding)
                .plateSurface(.missing)
            }
            .buttonStyle(.platePress)
#endif
        }
    }

    // MARK: - What it is called

    private var names: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            TextField("What is it?", text: $presenter.draft.name)
                .plateFont(.figure)
                .accessibilityLabel("Food Name")
            TextField("Add a brand", text: $presenter.draft.brandName)
                .plateFont(.body)
                .accessibilityLabel("Brand Name")
        }
        .focused($isWriting)
        .textInputAutocapitalization(.words)
        .submitLabel(.done)
        .padding(PlateMetrics.padding)
        .plateSurface()
    }

    // MARK: - What its figures are for

    /// Before the figures: the same number is another food in 100 g than in one portion.
    private var basis: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text("These figures are for").plateFont(.detailStrong).foregroundStyle(.inkSecondary)
            SegmentPills(
                options: presenter.bases,
                selection: Binding(get: { presenter.draft.basis }, set: { presenter.onBasisPicked($0) }),
                title: \.title
            )
        }
        .padding(.vertical, Spacing.xs)
    }

    // MARK: - Its figures

    private var figures: some View {
        PlateGrid(columns: dynamicTypeSize.isAccessibilitySize ? 1 : 2) {
            figure(.energy)
                .overlay(alignment: .topTrailing) {
                    Button(presenter.draft.energyUnit.acronym) { presenter.onEnergyUnitPressed() }
                        .plateFont(.noteStrong)
                        .foregroundStyle(.inkSecondary)
                        .frame(minWidth: PlateMetrics.target, minHeight: PlateMetrics.target)
                        .contentShape(.rect)
                        .buttonStyle(.platePress)
                        .accessibilityHint("Switches between kilocalories and kilojoules")
                }
            figure(.protein)
            figure(.carbs)
            figure(.fat)
        }
    }

    private func name(of field: CreateFoodPresenter.Field) -> String {
        switch field {
        case .energy: String(localized: "Calories")
        case .protein: String(localized: "Protein")
        case .carbs: String(localized: "Carbs")
        case .fat: String(localized: "Fat")
        case .portion: String(localized: "How Much")
        }
    }

    private func figure(_ field: CreateFoodPresenter.Field) -> some View {
        let name = name(of: field)
        let isOpen = presenter.typing != nil && presenter.field == field
        // These two have theirs at the corner, where it can be changed.
        let hasUnitButton = field == .energy || field == .portion
        let known = presenter.value(of: field).map { $0.formatted(.number.precision(.fractionLength(0...1))) }
        let shown = isOpen ? presenter.typing?.display() : known
        return Button { presenter.onFieldPressed(field) } label: {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(verbatim: name).plateFont(.plateTitle)
                Figure(shown ?? "?", unit: shown == nil || hasUnitButton ? nil : presenter.unit(of: field))
                    .foregroundStyle(shown == nil ? Color.inkTertiary : .inkPrimary)
            }
            .padding(PlateMetrics.padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .plateSurface(shown == nil ? .missing : .surface, isRinged: isOpen)
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: name))
        .accessibilityValue(known.map { Text(verbatim: "\($0) \(presenter.unit(of: field))") } ?? Text("not known"))
        .accessibilityHint("Opens the keypad")
        .accessibilityAddTraits(isOpen ? [.isButton, .isSelected] : .isButton)
    }

    // MARK: - One portion

    private var portion: some View {
        PlateGrid(columns: dynamicTypeSize.isAccessibilitySize ? 1 : 2) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("One Portion").plateFont(.plateTitle)
                TextField("bar, slice, pot", text: $presenter.draft.portionName)
                    .plateFont(.figureSmall)
                    .focused($isWriting)
                    .textInputAutocapitalization(.never)
                    .submitLabel(.done)
                    .accessibilityLabel("What one is called")
                    .frame(maxHeight: .infinity)
            }
            .padding(PlateMetrics.padding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .plateSurface()
            figure(.portion)
                .overlay(alignment: .topTrailing) {
                    Button(presenter.unit(of: .portion)) {
                        presenter.onPortionUnitPressed(isLiquid: !presenter.isPortionLiquid)
                    }
                    .plateFont(.noteStrong)
                    .foregroundStyle(.inkSecondary)
                    .frame(minWidth: PlateMetrics.target, minHeight: PlateMetrics.target)
                    .contentShape(.rect)
                    .buttonStyle(.platePress)
                    .accessibilityHint("Switches between grams and milliliters")
                }
        }
    }

    // MARK: - The rest

    private var others: some View {
        VStack(spacing: PlateMetrics.gap) {
            row(
                String(localized: "More Nutrients"),
                detail: presenter.draft.extraCount == 0 ? String(localized: "None") : presenter.draft.extraCount.formatted(),
                symbol: Symbol.add,
                action: presenter.onMorePressed
            )
#if !targetEnvironment(macCatalyst)
            row(
                String(localized: "Barcode"),
                detail: presenter.draft.barcode ?? String(localized: "None"),
                symbol: Symbol.barcode,
                action: presenter.onBarcodeScannerPressed
            )
            if let barcode = presenter.draft.barcode {
                barcodes.generateBarcode(text: barcode)
                    .accessibilityHidden(true)
                    .frame(maxWidth: .infinity)
                    .padding(PlateMetrics.padding)
                    .plateSurface()
            }
#endif
            row(
                String(localized: "Picture"),
                detail: presenter.shownPicture?.title ?? String(localized: "photo.none", defaultValue: "None"),
                symbol: Symbol.photo,
                picture: presenter.shownPicture,
                action: presenter.onPicturePressed
            )
        }
    }

    /// What a change reaches, and what it doesn't.
    private var reach: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            let recipes = presenter.recipesWithIt.count
            if recipes > 0 { Text("It is in \(recipes) recipes, which change with it.") }
            Text("Older meals keep what they were logged with.")
        }
        .plateFont(.body)
        .foregroundStyle(.inkSecondary)
        .padding(.vertical, Spacing.xs)
    }

    private func row(
        _ title: String,
        detail: String,
        symbol: String,
        picture: FoodPicture? = nil,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: Spacing.m) {
                Image(systemName: symbol).plateFont(.action).accessibilityHidden(true)
                Text(verbatim: title).plateFont(.plateTitle)
                Spacer(minLength: Spacing.s)
                Text(verbatim: detail).plateFont(.detail).monospacedDigit().foregroundStyle(.inkSecondary)
                if let picture { FoodArt(name: "", picked: picture, size: ControlSize.icon) }
            }
            .padding(PlateMetrics.padding)
            .frame(maxWidth: .infinity, minHeight: PlateMetrics.action)
            .plateSurface()
        }
        .buttonStyle(.platePress)
    }

    // MARK: - The foot

    /// What is being typed, for how much, and the number itself: the keypad can cover the plate it goes in.
    private func typingTitle(_ entry: KeypadEntry) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
            Text(verbatim: name(of: presenter.field)).plateFont(.detailStrong)
            if !presenter.isEditing || presenter.field != .portion {
                Text("in \(presenter.draft.basisAmount)").plateFont(.detail).foregroundStyle(.inkSecondary)
            }
            Spacer(minLength: Spacing.s)
            Figure(entry.display(), unit: presenter.unit(of: presenter.field), font: .footFigure).layoutPriority(1)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement(children: .combine)
    }

    private enum Phase { case food, typing, scanning }

    private var phase: Phase {
        if presenter.scan != nil { return .scanning }
        return presenter.typing == nil ? .food : .typing
    }

    @ViewBuilder
    private var foot: some View {
        if let scan = presenter.scan {
            scanner(scan).transition(.opacity)
        } else if let typing = Binding(whileTyping: $presenter.typing) {
            VStack(spacing: PlateMetrics.gap) {
                typingTitle(typing.wrappedValue)
                Keypad(entry: typing)
                HStack(spacing: PlateMetrics.gap) {
                    Button("Clear", action: presenter.onClearPressed).buttonStyle(.plateQuietWide)
                    Button(Keypad.setTitle, systemImage: Symbol.selected, action: presenter.onTypedPressed).buttonStyle(.platePrimaryWide)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: Spacing.m) {
                if let missing = presenter.missing {
                    Text(verbatim: missing).plateFont(.note).foregroundStyle(.inkSecondary)
                }
                Button(presenter.isHandedOn ? "Save and Add" : "Save", systemImage: Symbol.selected, action: presenter.onSavePressed)
                    .buttonStyle(.platePrimaryWide)
                    .disabled(!presenter.canSave)
            }
        }
    }
}

extension CoreBuilder {
    func createFoodView(router: AnyRouter, delegate: CreateFoodDelegate) -> some View {
        CreateFoodView(
            presenter: CreateFoodPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                delegate: delegate
            ),
            scanner: { self.barcodeScannerView(router: router, delegate: $0) }
        )
    }
}

extension CoreRouter {
    func showCreateFoodView(delegate: CreateFoodDelegate) {
        router.showScreen(.sheet, onDidDismiss: delegate.onDidDismiss) { router in
            builder.createFoodView(router: router, delegate: delegate)
        }
    }
}

#Preview("Blank") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.createFoodView(router: router, delegate: CreateFoodDelegate())
    }
}

#Preview("Editing") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.createFoodView(router: router, delegate: CreateFoodDelegate(editing: .mockGreekYogurt))
    }
}

#Preview("From a label") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.createFoodView(router: router, delegate: CreateFoodDelegate(label: .mockGreekYogurt, onSaved: { _ in }))
    }
}
