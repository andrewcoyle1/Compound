//
//  TrayFoot.swift
//  Compound
//
//  The meal logger's foot: what the day would have left and Log, over the ways to find a food that has no
//  tile. While an amount is changed, that is what it holds instead.
//

import SwiftUI

struct TrayFoot: View {
    @Bindable var presenter: AddMealPresenter
    @FocusState.Binding var isTyping: Bool
    let isSearching: Bool

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(spacing: Spacing.m) {
            // Only the field stays while it is typed in.
            if !isSearching {
                Group {
                    if presenter.settings.showCaloriesRing {
                        let figure = presenter.figure
                        FootFigure(
                            figure: figure.calories.formatted(.number.precision(.fractionLength(0))),
                            detail: figure.label,
                            method: figure.kind == .eaten ? nil : .calorieAdherenceBand
                        ) {
                            LogButton(presenter: presenter)
                        }
                    } else {
                        LogButton(presenter: presenter).frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    // At the largest sizes they are on the page, which scrolls.
                    if !dynamicTypeSize.isAccessibilitySize { TrayMeters(presenter: presenter) }
                }
                .transition(.opacity)
            }
            HStack(spacing: Spacing.s) {
                field
                if isSearching {
                    Button("Stop Searching", systemImage: Symbol.close) {
                        presenter.search.text = ""
                        isTyping = false
                    }
                    .buttonStyle(.plateRound)
                } else {
                    #if !targetEnvironment(macCatalyst)
                    Button("Scan Barcode", systemImage: Symbol.barcode, action: presenter.onBarcodePressed)
                        .buttonStyle(.plateRound)
                    #endif
                    Button("Photograph a Meal", systemImage: Symbol.camera) { presenter.onPhotographPressed() }
                        .buttonStyle(.plateRound)
                }
            }
        }
    }

    private var field: some View {
        @Bindable var search = presenter.search
        return HStack(spacing: Spacing.s) {
            Image(systemName: Symbol.search)
                .plateFont(.detail)
                .foregroundStyle(.inkSecondary)
                .accessibilityHidden(true)
            TextField("Search or describe", text: $search.text)
                .plateFont(.body)
                .focused($isTyping)
                .autocorrectionDisabled()
                .submitLabel(.search)
        }
        .padding(.horizontal, Spacing.l)
        .frame(maxWidth: .infinity, minHeight: PlateMetrics.action)
        .background(.quietFill, in: .capsule)
        .contentShape(.capsule)
        .onTapGesture { isTyping = true }
    }
}

/// Logs the plate, and says how much is on it.
struct LogButton: View {
    let presenter: AddMealPresenter

    var body: some View {
        let calories = presenter.mealLog.totalCalories.formatted(.number.precision(.fractionLength(0)))
        let isEmpty = presenter.mealLog.items.isEmpty
        return Button { presenter.onLogPressed() } label: {
            Group {
                switch (presenter.isPicking, isEmpty) {
                case (true, true): Text("Add")
                case (true, false): Text("Add \(calories)")
                case (false, true): Text("Log")
                case (false, false): Text("Log \(calories)")
                }
            }
            .monospacedDigit()
            .contentTransition(.numericText())
            .reducedMotionAnimation(.plate, value: calories)
        }
        .buttonStyle(.platePrimary)
        .disabled(isEmpty || presenter.isSaving)
        .accessibilityLabel(spokenLog(calories, isEmpty: isEmpty))
    }

    private func spokenLog(_ calories: String, isEmpty: Bool) -> Text {
        if presenter.isPicking { return isEmpty ? Text("Add to Meal") : Text("Add to the meal, \(calories) kcal") }
        return isEmpty ? Text("Log Meal") : Text("Log this meal, \(calories) kcal")
    }
}

/// The day's macros, with what the plate would add to them drawn fainter.
struct TrayMeters: View {
    let presenter: AddMealPresenter

    var body: some View {
        if presenter.showsMacros, let target = presenter.dailyTarget {
            MacroBars(
                eaten: presenter.eaten,
                targets: MacroBars.Amounts(target),
                adding: presenter.adding,
                shown: presenter.macrosShown
            )
        }
    }
}

/// What is being changed, and what it comes to.
struct AmountTitle: View {
    let edit: AmountEdit

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
            Text(verbatim: edit.original.displayName).plateFont(.plateTitle).lineLimit(1)
            Spacer(minLength: 0)
            let calories = Format.kcal(edit.item.calories ?? 0)
            Text(verbatim: calories)
                .plateFont(.detail)
                .monospacedDigit()
                .foregroundStyle(.inkSecondary)
                .contentTransition(.numericText())
                .reducedMotionAnimation(.plate, value: calories)
                .fixedSize()
        }
    }
}

/// The units a food can be counted in, or the only one it has.
struct AmountUnitPicker: View {
    let edit: AmountEdit
    let onPick: (String) -> Void

    var body: some View {
        if edit.units.isEmpty {
            Text(verbatim: edit.base).plateFont(.detailStrong).foregroundStyle(.inkSecondary)
        } else {
            Picker("Unit", selection: Binding(get: { edit.unitName }, set: { onPick($0) })) {
                ForEach(edit.units.map(\.name) + [edit.base], id: \.self) { Text(verbatim: $0).tag($0) }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .fixedSize()
        }
    }
}

/// How much of a food was eaten, typed in large where the tile's own amount has risen to. The plate follows
/// as it is typed.
struct AmountFoot: View {
    let presenter: AddMealPresenter
    let edit: AmountEdit
    /// Where on the screen its tile's amount was.
    let start: CGPoint?

    @FocusState private var isTyping: Bool
    @State private var selection: TextSelection?

    private var name: String { edit.original.displayName }

    var body: some View {
        VStack(spacing: Spacing.m) {
            AmountTitle(edit: edit)
            HStack(spacing: Spacing.s) {
                Button("Less \(name)", systemImage: Symbol.decrease) { change { $0.nudge(isUp: false) } }
                    .buttonStyle(.plateRound)
                amount.frame(maxWidth: .infinity)
                Button("More \(name)", systemImage: Symbol.add) { change { $0.nudge(isUp: true) } }
                    .buttonStyle(.plateRound)
            }
            TrayMeters(presenter: presenter)
            actions
        }
        .onAppear { isTyping = true }
        .onChange(of: isTyping) { _, isTyping in
            // All of it selected, so typing replaces the amount.
            if isTyping, !edit.text.isEmpty { selection = TextSelection(range: edit.text.startIndex..<edit.text.endIndex) }
        }
    }

    /// Sets another amount than what is typed. The old text's selection may not fit the new one.
    private func change(_ change: (inout AmountEdit) -> Void) {
        selection = nil
        presenter.onAmountChanged(change)
    }

    private var amount: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
            TextField(
                "0",
                text: Binding(
                    get: { edit.text },
                    set: { typed in
                        guard typed != edit.text else { return }
                        presenter.onAmountChanged { $0.type(typed) }
                    }
                ),
                selection: $selection
            )
            .plateFont(.footFigure)
            .monospacedDigit()
            .keyboardType(.decimalPad)
            .multilineTextAlignment(.trailing)
            .focused($isTyping)
            .fixedSize()
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .accessibilityLabel("Amount")
            AmountUnitPicker(edit: edit) { name in change { $0.count(in: name) } }
        }
        .rises(from: start)
    }

    private var actions: some View {
        HStack(spacing: Spacing.s) {
            if !edit.isUsual, let usual = edit.usual {
                Button("Usual \(usual.formattedAmount)") { change { $0.useUsual() } }
                    .buttonStyle(.plateQuiet)
            }
            Button("Remove", role: .destructive) { presenter.onAmountRemoved() }
                .buttonStyle(.plateQuiet)
            Spacer(minLength: 0)
            Button("Done") { presenter.onAmountDone() }
                .buttonStyle(.platePrimary)
        }
    }
}
