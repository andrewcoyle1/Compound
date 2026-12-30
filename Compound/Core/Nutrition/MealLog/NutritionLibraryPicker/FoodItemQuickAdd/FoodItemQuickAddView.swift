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
                TextField("What was it?", text: $presenter.quickAddName)
                    .plateFont(.plateTitle)
                    .submitLabel(.done)
                    .padding(PlateMetrics.padding)
                    .plateSurface()
                    .accessibilityLabel("Name")
                energy
                macros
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
    }

    // MARK: - The energy

    @ViewBuilder
    private var energy: some View {
        let shown = isTypingEnergy ? presenter.typing?.display() ?? "" : NutrientLine.whole(presenter.energyShown)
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
        if presenter.macrosDisagree {
            Button("Macros add up to \(presenter.macroEnergyInSelectedUnit) \(presenter.unitOfEnergy.acronym)", action: presenter.onUseMacrosPressed)
                .buttonStyle(PickStyle(isPicked: false))
                .accessibilityHint("Uses this amount")
        }
        PlateGrid(columns: 2) {
            ForEach(EnergyUnit.allCases, id: \.self) { unit in
                Button(unit.name) { presenter.onEnergyUnitPressed(unit) }
                    .buttonStyle(PickStyle(isPicked: unit == presenter.unitOfEnergy, isWide: true))
            }
        }
    }

    // MARK: - The macros

    private var macros: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text("Add these if you know them").plateFont(.detailStrong).foregroundStyle(.inkSecondary)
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
            if let typing = Binding($presenter.typing) {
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
        HStack(spacing: PlateMetrics.gap) {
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
