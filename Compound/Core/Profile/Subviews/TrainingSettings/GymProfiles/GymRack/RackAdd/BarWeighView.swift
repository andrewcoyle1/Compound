//
//  BarWeighView.swift
//  Compound
//

import SwiftUI

/// A bar with no number on it: stand on the scale with it, then without.
struct BarWeighView: View {
    let presenter: RackAddPresenter

    private enum Side {
        case with, without
    }

    @State private var side = Side.with
    @State private var entry = KeypadEntry(0, fractionDigits: 1, wholeDigits: 3)

    var body: some View {
        PlanPage(title: String(localized: "Bar"), subtitle: String(localized: "no number on it")) {
            StageTitle(title: String(localized: "Weigh it yourself"))
            Text("Stand on your scale with it, then without.").plateFont(.body).foregroundStyle(.inkSecondary)
            PlateGrid {
                reading(.with, title: String(localized: "With It"), value: presenter.weighing.with)
                reading(.without, title: String(localized: "Without"), value: presenter.weighing.without)
            }
            if let weighed = presenter.weighed {
                Figure(WeightStepper.format(weighed), unit: presenter.unit.abbreviation, font: .hero)
            }
            ChoiceRow(
                title: String(localized: "I can't weigh it"), detail: String(localized: "log only the plates"),
                symbol: "questionmark.circle", isPicked: false, action: presenter.onCantWeighPressed
            )
            ProgressNote(
                symbol: Symbol.scaleWeight,
                title: String(localized: "This isn't a weigh-in"),
                detail: String(localized: "Neither number goes in your weight.")
            )
        }
        .footActions {
            Keypad(entry: Binding { entry } set: { typed($0) })
            Button(action: presenter.onWeighedPressed) {
                Text(verbatim: presenter.weighed.map {
                    String(localized: "It's \(GymEquipmentFormat.weight($0, presenter.unit))")
                } ?? String(localized: "Two Numbers Needed"))
            }
            .buttonStyle(.platePrimaryWide)
            .disabled(presenter.weighed == nil)
        }
    }

    private func reading(_ which: Side, title: String, value: Double) -> some View {
        ChoicePlate(
            title: title,
            detail: value > 0 ? GymEquipmentFormat.weight(value, presenter.unit) : String(localized: "not yet"),
            isPicked: side == which
        ) {
            side = which
            entry = KeypadEntry(value, fractionDigits: 1, wholeDigits: 3)
        }
    }

    private func typed(_ new: KeypadEntry) {
        entry = new
        var weighing = presenter.weighing
        if side == .with { weighing.with = new.value } else { weighing.without = new.value }
        presenter.onWeighed(weighing)
    }
}

extension CoreRouter {
    func showBarWeighView(presenter: RackAddPresenter) {
        router.showScreen(.push) { _ in
            BarWeighView(presenter: presenter)
        }
    }
}
