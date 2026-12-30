//
//  MealDetailSheets.swift
//  Compound
//
//  What opens over a logged meal: everything else it can do, when it was, a note, all its nutrients, and
//  having it again.
//

import SwiftUI

struct MealDetailSheets: ViewModifier {
    @Bindable var presenter: MealDetailPresenter

    func body(content: Content) -> some View {
        content.sheet(item: $presenter.sheet) { sheet in
            switch sheet {
            case .more: MealMoreSheet(presenter: presenter)
            case .time: MealTimeSheet(date: presenter.meal.date, onDone: presenter.onTimeChanged)
            case .again: LogAgainSheet(presenter: presenter)
            case .note: MealNoteSheet(note: presenter.meal.notes ?? "", onDone: presenter.onNoteChanged)
            case .nutrients: AllNutrientsSheet(title: MealName(at: presenter.meal.date).title, nutrients: presenter.meal.totalNutrients)
            }
        }
    }
}

private struct MealMoreSheet: View {
    let presenter: MealDetailPresenter

    var body: some View {
        SheetFrame {
            Text(verbatim: MealName(at: presenter.meal.date).title).plateFont(.title).accessibilityAddTraits(.isHeader)
            PlateGrid(columns: 3) {
                SheetTile(title: "Log Again", symbol: Symbol.logAgain, action: presenter.onLogAgainPressed)
                SheetTile(title: "Ate Part of It", symbol: Symbol.part) {
                    presenter.sheet = nil
                    presenter.onPartPressed()
                }
                SheetTile(
                    title: "When",
                    detail: presenter.meal.date.formatted(date: .omitted, time: .shortened),
                    symbol: Symbol.duration
                ) { presenter.sheet = .time }
                SheetTile(title: "Note", detail: presenter.meal.notes.flatMap { $0.isEmpty ? nil : $0 }, symbol: Symbol.note) {
                    presenter.sheet = .note
                }
                SheetTile(title: "All Nutrients", symbol: Symbol.nutrition) { presenter.sheet = .nutrients }
            }
            Button("Delete Meal", systemImage: Symbol.delete, role: .destructive, action: presenter.onDeletePressed)
                .buttonStyle(PlateCanvasStyle())
        }
    }
}

/// When a meal was eaten. The meal keeps its own time until Save.
private struct MealTimeSheet: View {
    @State var date: Date
    let onDone: (Date) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                DatePicker("Eaten at", selection: $date, displayedComponents: [.date, .hourAndMinute])
                    .datePickerStyle(.graphical)
                    .padding(.horizontal)
            }
            .navigationTitle("When was it?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm) {
                        onDone(date)
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

private struct MealNoteSheet: View {
    @State var note: String
    let onDone: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @FocusState private var isTyping: Bool

    var body: some View {
        NavigationStack {
            TextField("Where you were, how it was made", text: $note, axis: .vertical)
                .plateFont(.body)
                .lineLimit(4...12)
                .focused($isTyping)
                .padding(PlateMetrics.padding)
                .plateSurface()
                .padding(.horizontal, Spacing.l)
                .frame(maxHeight: .infinity, alignment: .top)
                .background(Color.canvas)
                .navigationTitle("Note")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .cancel) { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(role: .confirm) {
                            onDone(note.trimmingCharacters(in: .whitespacesAndNewlines))
                            dismiss()
                        }
                    }
                }
        }
        .presentationDetents([.medium])
        .onAppear { isTyping = true }
    }
}

/// The same meal at another time, whole or half.
private struct LogAgainSheet: View {
    @Bindable var presenter: MealDetailPresenter

    var body: some View {
        let again = presenter.mealAgain
        SheetFrame {
            Text("Log It Again").plateFont(.title).accessibilityAddTraits(.isHeader)
            PlateGrid(columns: presenter.againTimes.count) {
                ForEach(presenter.againTimes, id: \.self) { time in
                    Button(title(of: time)) { presenter.again.time = time }
                        .buttonStyle(PickStyle(isPicked: presenter.again.time == time, isWide: true))
                }
            }
            PlateGrid(columns: 3) {
                ForEach(LogAgain.Portion.allCases, id: \.self) { portion in
                    Button(portion == .same ? "The Same" : "Half") { presenter.again.portion = portion }
                        .buttonStyle(PickStyle(isPicked: presenter.again.portion == portion, isWide: true))
                }
                Button("Change It", action: presenter.onChangeAgainPressed)
                    .buttonStyle(PickStyle(isPicked: false, isWide: true))
            }
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Figure(NutrientLine.whole(again.totalCalories), unit: "kcal", font: .footFigure)
                Text(verbatim: again.items.map(\.displayName).formatted(.list(type: .and)))
                    .plateFont(.body)
                    .foregroundStyle(.inkSecondary)
            }
        }
        .footAction(
            String(localized: "Log for \(again.date.formatted(.dateTime.weekday(.abbreviated).hour().minute()))"),
            symbol: Symbol.selected,
            action: presenter.onLogAgainConfirmed
        )
    }

    private func title(of time: LogAgain.Time) -> LocalizedStringKey {
        switch time {
        case .now: "Now"
        case .evening: "This Evening"
        case .tomorrow: "Tomorrow"
        }
    }
}

/// Every nutrient that is known, for an amount. One that isn't recorded is left out, never shown as zero.
struct AllNutrientsSheet: View {
    let title: String
    let nutrients: NutrientMap

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(Macros.allCases, id: \.self) { category in
                    let keys = nutrients.recordedKeys(in: category)
                    if !keys.isEmpty {
                        Section(category.name) {
                            ForEach(keys, id: \.self) { key in
                                LabeledContent(key.name, value: text(of: key))
                            }
                        }
                    }
                }
            }
            .navigationTitle(Text(verbatim: title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
            }
        }
    }

    private func text(of key: NutrientKey) -> String {
        let value = nutrients[key] ?? 0
        let digits = key == .calories || value >= 10 ? 0 : 1
        return "\(value.formatted(.number.precision(.fractionLength(digits)))) \(key.unit)"
    }
}
