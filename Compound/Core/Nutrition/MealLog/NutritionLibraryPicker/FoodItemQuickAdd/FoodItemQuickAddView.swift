import SwiftUI

struct FoodItemQuickAddDelegate {
    /// What is already on the plate this is for, and when that is eaten.
    var plate: [MealItemModel] = []
    var plateDate: Date?
    /// Hands the composed item back to the picker, the same way every other picker mode does.
    var onPick: (MealItemModel) -> Void = { _ in }
    /// The plate's Log: adds these macros and logs the meal in one step.
    var onLog: (() -> Void)?
}

/// Just the calories, for a meal that can't be looked up, with its macros where they are known.
struct FoodItemQuickAddView: View {

    @State var presenter: FoodItemQuickAddPresenter
    let delegate: FoodItemQuickAddDelegate

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var isTypingEnergy: Bool { presenter.typing != nil && presenter.field == .energy }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                energy.settles(0)
                if !presenter.repeats.isEmpty, presenter.typing == nil { repeats.settles(1) }
                if canBeWholeDay { wholeDay.settles(1) }
                macros.settles(2)
                if !presenter.isWholeDay { drinks.settles(3) }
                name.settles(4)
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
            .frame(maxWidth: ContentWidth.readable)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .foregroundStyle(.inkPrimary)
        .background(Color.canvas)
        .safeAreaInset(edge: .bottom, spacing: 0) { foot }
        .onAppear { presenter.onViewAppear(delegate: delegate) }
    }

    private var canBeWholeDay: Bool { presenter.canBeWholeDay(delegate: delegate) }

    private func title(_ words: LocalizedStringKey) -> some View {
        Text(words)
            .plateFont(.detailStrong)
            .foregroundStyle(.inkSecondary)
            .accessibilityAddTraits(.isHeader)
    }

    // MARK: - The energy

    @ViewBuilder
    private var energy: some View {
        let shown = isTypingEnergy ? presenter.typing?.display() ?? "" : NutrientLine.whole(presenter.energyShown)
        HStack(alignment: .top) {
            Button { presenter.onFieldPressed(.energy) } label: {
                Figure(
                    shown,
                    unit: presenter.unitOfEnergy.acronym,
                    font: dynamicTypeSize.isAccessibilitySize ? .figureHuge : .hero,
                    unitColor: .inkPrimary
                )
                .contentShape(.rect)
            }
            .buttonStyle(.platePress)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Energy")
            .accessibilityValue(Text(verbatim: "\(shown) \(presenter.unitOfEnergy.acronym)"))
            .accessibilityHint("Opens the keypad")
            .accessibilityAddTraits(.isButton)
            Spacer(minLength: 0)
            MethodInfoButton(.quickAdd, color: .inkSecondary)
        }
        if presenter.unitOfEnergy == .kjoule, !isTypingEnergy {
            Text(verbatim: Format.kcal(presenter.resolvedCalories)).plateFont(.detailStrong).foregroundStyle(.inkSecondary)
        }
        if presenter.typing == nil, !dynamicTypeSize.isAccessibilitySize {
            Ruler(
                String(localized: "Energy"),
                value: Binding(get: { presenter.energyShown }, set: { presenter.onEnergyChanged($0) }),
                scale: presenter.scale,
                spoken: { "\(NutrientLine.whole($0)) \(presenter.unitOfEnergy.acronym)" }
            )
            .id("\(presenter.unitOfEnergy.rawValue) \(presenter.scale.range.upperBound)")
            .padding(.horizontal, -Spacing.l)
        }
        if !presenter.sizes.isEmpty, presenter.typing == nil { sizes }
        if presenter.macrosDisagree { disagreement }
        PlateGrid(columns: 2) {
            ForEach(EnergyUnit.allCases, id: \.self) { unit in
                Button(unit.name) { presenter.onEnergyUnitPressed(unit) }
                    .buttonStyle(PickStyle(isPicked: unit == presenter.unitOfEnergy, isWide: true))
            }
        }
    }

    /// This person's own, at this time of day.
    private var sizes: some View {
        PlateGrid(columns: dynamicTypeSize.isAccessibilitySize ? 2 : presenter.sizes.count) {
            ForEach(presenter.sizes) { size in
                Button(size.name.title) { presenter.onSizePressed(size) }
                    .buttonStyle(PickStyle(isPicked: presenter.isPicked(size), isWide: true))
                    .accessibilityValue(Text(verbatim: Format.kcal(size.calories)))
            }
        }
    }

    private var disagreement: some View {
        let macros = "\(presenter.macroEnergyInSelectedUnit.formatted()) \(presenter.unitOfEnergy.acronym)"
        return VStack(alignment: .leading, spacing: Spacing.s) {
            Text("Your macros add up to \(macros)").plateFont(.plateTitle)
            Text("Either can be right: labels round, and fiber counts for less. What you set is what is logged.")
                .plateFont(.note)
                .foregroundStyle(.inkSecondary)
            Button("Use \(macros)", action: presenter.onUseMacrosPressed).buttonStyle(PlateCanvasStyle())
        }
        .padding(PlateMetrics.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface()
    }

    // MARK: - What it can start from

    private var repeats: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            title("You've had this before")
            PlateGrid {
                ForEach(presenter.repeats) { meal in
                    ChoicePlate(
                        title: meal.item.displayName,
                        detail: String(localized: "\(Format.kcal(meal.calories)), \(meal.times) times"),
                        isPicked: presenter.quickAddName == meal.item.displayName,
                        action: { presenter.onRepeatPressed(meal) }
                    )
                }
            }
        }
    }

    private var wholeDay: some View {
        SwitchPlate(
            title: String(localized: "The Whole Day"),
            detail: String(localized: "Everything you ate that day, in one figure"),
            isOn: Binding(get: { presenter.isWholeDay }, set: { presenter.onWholeDayChanged($0) })
        )
    }

    private var drinks: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            title("Or a drink")
            PlateGrid(columns: dynamicTypeSize.isAccessibilitySize ? 1 : 3) {
                ForEach(QuickDrink.allCases) { drink in
                    let isPicked = presenter.drink == drink
                    ChoicePlate(
                        title: drink.title,
                        detail: isPicked && presenter.glasses > 1
                            ? String(localized: "\(presenter.glasses) of \(drink.milliliters) ml")
                            : String(localized: "\(drink.milliliters) ml"),
                        isPicked: isPicked,
                        action: { presenter.onDrinkPressed(drink) }
                    )
                    .accessibilityHint(isPicked ? Text("Adds another") : Text(verbatim: ""))
                }
            }
        }
    }

    private var name: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            title("A name, if you like")
            TextField(
                "Name",
                text: $presenter.quickAddName,
                prompt: Text(verbatim: presenter.mealName(delegate: delegate))
            )
            .plateFont(.plateTitle)
            .submitLabel(.done)
            .padding(PlateMetrics.padding)
            .plateSurface()
        }
    }

    // MARK: - The macros

    private var macros: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            title("The calories are enough. Add these if you know them.")
            PlateGrid(columns: dynamicTypeSize.isAccessibilitySize ? 1 : 2) {
                macro(.protein, name: String(localized: "Protein"), color: .protein)
                macro(.carbs, name: String(localized: "Carbs"), color: .carbs)
                macro(.fat, name: String(localized: "Fat"), color: .fat)
                macro(.alcohol, name: String(localized: "Alcohol"), color: .inkTertiary)
            }
        }
    }

    private func macro(_ field: FoodItemQuickAddPresenter.Field, name: String, color: some ShapeStyle) -> some View {
        let isOpen = presenter.typing != nil && presenter.field == field
        let known = presenter.amount(of: field).map { $0.formatted(.number.precision(.fractionLength(0...1))) }
        let figure = isOpen ? presenter.typing?.display() : known
        return Button { presenter.onFieldPressed(field) } label: {
            VStack(spacing: Spacing.xs) {
                if let figure {
                    Figure(figure, unit: "g", font: .figure)
                } else {
                    Image(systemName: Symbol.add).plateFont(.action)
                }
                HStack(spacing: Spacing.xs) {
                    Circle().fill(color).frame(width: Spacing.s, height: Spacing.s)
                    Text(verbatim: name).plateFont(.detailStrong)
                }
            }
            .frame(maxWidth: .infinity, minHeight: PlateMetrics.actionWide)
            .padding(.vertical, Spacing.s)
            .plateSurface(figure == nil ? .missing : .surface)
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: name))
        .accessibilityValue(known.map { Text(verbatim: "\($0) g") } ?? Text("not known"))
        .accessibilityHint("Opens the keypad")
        .accessibilityAddTraits(isOpen ? [.isButton, .isSelected] : .isButton)
    }

    // MARK: - The foot

    private var foot: some View {
        VStack(spacing: PlateMetrics.gap) {
            if let typing = Binding(whileTyping: $presenter.typing) {
                Keypad(entry: typing)
                Button(
                    "Set \(typing.wrappedValue.display()) \(presenter.field == .energy ? presenter.unitOfEnergy.acronym : "g")",
                    systemImage: Symbol.selected,
                    action: presenter.onTypedPressed
                )
                .buttonStyle(.platePrimaryWide)
            } else {
                DayLeftCard(day: presenter.dayLeft(delegate: delegate))
                buttons
            }
        }
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.s)
        .frame(maxWidth: ContentWidth.readable)
        .frame(maxWidth: .infinity)
        .background(Color.canvas)
    }

    private var buttons: some View {
        PlateButtonPair(spacing: PlateMetrics.gap) {
            if let onLog = delegate.onLog {
                Button("Add to Plate", systemImage: Symbol.add) { presenter.onQuickAddPressed(delegate: delegate) }
                    .buttonStyle(PlateCanvasStyle())
                Button("Log It", systemImage: Symbol.selected) { presenter.onLogPressed(delegate: delegate, onLog: onLog) }
                    .buttonStyle(.platePrimaryWide)
            } else {
                Button("Add to Plate", systemImage: Symbol.add) { presenter.onQuickAddPressed(delegate: delegate) }
                    .buttonStyle(.platePrimaryWide)
            }
        }
        .disabled(!presenter.canSubmit)
    }
}

enum NutritionWeightUnit: String, PickableUnit {
    
    var id: String { self.rawValue }
    case grams
    case ounces
    
    var name: String {
        switch self {
        case .grams: return String(localized: "grams")
        case .ounces: return String(localized: "ounces")
        }
    }
    
    var acronym: String {
        switch self {
        case .grams: return "g"
        case .ounces: return "oz"
        }
    }
}

enum NutritionVolumeUnit: String, PickableUnit {
    
    var id: String { self.rawValue }
    case millileter
    case flOunce
    
    var name: String {
        switch self {
        case .millileter: return String(localized: "milliliters")
        case .flOunce: return String(localized: "fluid ounces")
        }
    }
    
    var acronym: String {
        switch self {
        case .millileter: return "ml"
        case .flOunce: return "fl oz"
        }
    }
}

enum EnergyUnit: String, PickableUnit {
    
    var id: String { self.rawValue }
    case kcal
    case kjoule
    
    var name: String {
        switch self {
        case .kcal: return String(localized: "Kilocalories")
        case .kjoule: return String(localized: "Kilojoules")
        }
    }
    
    var acronym: String {
        switch self {
        case .kcal: return "kcal"
        case .kjoule: return "kJ"
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    let delegate = FoodItemQuickAddDelegate()
    
    return RouterView { router in
        builder.foodItemQuickAddView(router: router, delegate: delegate)
    }
}

extension CoreBuilder {
    
    func foodItemQuickAddView(router: AnyRouter, delegate: FoodItemQuickAddDelegate) -> some View {
        FoodItemQuickAddView(
            presenter: FoodItemQuickAddPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            delegate: delegate
        )
    }
    
}
