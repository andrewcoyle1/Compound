//
//  FoodFiguresSheet.swift
//  Compound
//

import SwiftUI

/// A food's calories, protein, carbs and fat in 100 g, 100 ml or a serving, typed in or read from its label. It opens
/// from a meal the food is in and from Your Foods; `footer` is what only one of them has to say.
struct FoodFiguresSheet<Footer: View>: View {
    let title: String
    let figures: FoodFigures
    var labelNote: String?
    let canSave: Bool
    let onPress: (NutrientKey) -> Void
    let onType: @MainActor (KeypadEntry) -> Void
    /// `nil` where there is no camera to read one with.
    var onReadLabel: (() -> Void)?
    let onSave: () -> Void
    @ViewBuilder let footer: Footer

    var body: some View {
        SheetFrame(detents: [.large]) {
            SheetHeading(title: title, detail: subtitle)
            PlateGrid {
                ForEach(FoodFigures.keys, id: \.self) { tile($0) }
            }
            if let onReadLabel {
                Button("Read Them from the Label", systemImage: Symbol.camera, action: onReadLabel)
                    .buttonStyle(PlateCanvasStyle())
            }
            if let labelNote {
                ProgressNote(symbol: Symbol.warning, title: String(localized: "Another Measure"), detail: labelNote, isWarning: true)
            } else if figures.fromLabel > 0 {
                ProgressNote(symbol: Symbol.selected, title: String(localized: "\(figures.fromLabel) figures read from the label"))
            }
            footer
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: PlateMetrics.gap) {
                if let entry = figures.entry {
                    Keypad(entry: Binding(get: { entry }, set: { onType($0) }))
                }
                Button("Save the Figures", systemImage: Symbol.selected, action: onSave)
                    .buttonStyle(.platePrimaryWide)
                    .disabled(!canSave)
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
            .background(Color.canvas)
        }
        .reducedMotionAnimation(.plate, value: figures.open)
    }

    private var subtitle: String {
        if let unit = figures.countedIn {
            return String(localized: "\(figures.item.displayName), in 1 \(AmountFigure.unit(unit, count: 1))")
        }
        return figures.isLiquid
            ? String(localized: "\(figures.item.displayName), in 100 ml")
            : String(localized: "\(figures.item.displayName), in 100 g")
    }

    private func tile(_ key: NutrientKey) -> some View {
        let isOpen = figures.open == key
        let surface: PlateSurface = isOpen ? .picked : .surface
        let unit = key == .calories ? "kcal" : "g"
        let shown = isOpen ? figures.entry?.display() : figures.value(of: key).map { text($0, key) }
        return Button { onPress(key) } label: {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                HStack(spacing: Spacing.xs) {
                    Circle().fill(color(key)).frame(width: Spacing.s, height: Spacing.s)
                    Text(name(key)).plateFont(.plateTitle)
                }
                Spacer(minLength: 0)
                Figure(shown ?? "?", unit: unit, font: .figure, unitColor: surface.softInk)
                if figures.changed[key] != nil {
                    Text(was(figures.original[key], key, unit)).plateFont(.note).foregroundStyle(surface.softInk)
                }
            }
            .padding(PlateMetrics.padding)
            .frame(maxWidth: .infinity, minHeight: 100, maxHeight: .infinity, alignment: .topLeading)
            .plateSurface(surface)
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isOpen ? .isSelected : [])
    }

    private func was(_ value: Double?, _ key: NutrientKey, _ unit: String) -> LocalizedStringKey {
        guard let value else { return "was not known" }
        return "was \(text(value, key) + " " + unit)"
    }

    private func text(_ value: Double, _ key: NutrientKey) -> String {
        value.formatted(.number.precision(.fractionLength(0...(key == .calories ? 0 : 1))))
    }

    private func name(_ key: NutrientKey) -> LocalizedStringKey {
        switch key {
        case .calories: "Calories"
        case .protein: "Protein"
        case .carbs: "Carbs"
        default: "Fat"
        }
    }

    private func color(_ key: NutrientKey) -> Color {
        switch key {
        case .calories: .calories
        case .protein: .protein
        case .carbs: .carbs
        default: .fat
        }
    }
}

#Preview {
    if let figures = FoodFigures(food: FoodModel(authorId: "1", name: "Garlic", measurementMethod: .weight, nutrients: [:]), userId: "1") {
        FoodFiguresSheet(
            title: "Add Calories",
            figures: figures,
            canSave: false,
            onPress: { _ in },
            onType: { _ in },
            onReadLabel: { },
            onSave: { },
            footer: { EmptyView() }
        )
    }
}
