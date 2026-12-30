//
//  BalancePagesView.swift
//  Compound
//

import SwiftUI

/// What the plan asked for, beside what happened.
struct BalancePlanView: View {
    let presenter: EnergyBalancePresenter

    var body: some View {
        PlanPage(title: String(localized: "Energy Balance"), subtitle: presenter.subtitle) {
            StageTitle(title: presenter.againstPlanTitle)
            if let whole = presenter.whole, let planned = whole.planned {
                PlateGrid {
                    PlateCard(
                        title: String(localized: "You planned"), figure: presenter.whole(planned), detail: presenter.underOrOver(planned)
                    )
                    PlateCard(
                        title: String(localized: "You were"), figure: presenter.whole(whole.gap), detail: presenter.underOrOver(whole.gap),
                        surface: .picked
                    )
                }
            }
            if let note = presenter.tippingNote {
                ProgressNote(symbol: note.symbol, title: note.title, detail: note.detail)
            }
            ChoiceRow(
                title: String(localized: "Is the plan too much?"), detail: String(localized: "a smaller gap is easier to keep"),
                symbol: Symbol.settings, isPicked: false
            ) { presenter.onYourPlanPressed() }
            ProgressNote(
                symbol: Symbol.duration, title: String(localized: "No rush"),
                detail: String(localized: "One week doesn't change your target.")
            )
        }
        .footAction(String(localized: "Keep My Plan"), symbol: Symbol.selected) { presenter.onDonePressed() }
    }
}

/// The food says one thing and the scale another. Nobody can tell why from here, so it names what it could be.
struct BalanceScaleView: View {
    let presenter: EnergyBalancePresenter

    var body: some View {
        PlanPage(title: String(localized: "Energy Balance"), subtitle: String(localized: "the last 4 weeks")) {
            StageTitle(title: String(localized: "The scale says otherwise"))
            Text(verbatim: presenter.disagreementDetail).plateFont(.body).foregroundStyle(.inkSecondary)
            VStack(alignment: .leading, spacing: Spacing.l) {
                reason(Symbol.fat, String(localized: "Water"), String(localized: "salt, a hard week, your cycle"))
                reason(Symbol.meal, String(localized: "Food that isn't logged"), String(localized: "oil, drinks, weekends"))
                reason(Symbol.duration, String(localized: "Not enough time"), String(localized: "4 weeks can hide a change"))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Spacing.l)
            .plateSurface()
            ProgressNote(
                symbol: "questionmark.circle", title: String(localized: "We can't tell which"),
                detail: String(localized: "So we don't pick one for you.")
            )
            ProgressNote(
                symbol: Symbol.calories, title: String(localized: "Your burn will follow"),
                detail: String(localized: "If this goes on, the estimate moves by itself."), method: .adaptiveExpenditure
            )
        }
        .footAction(String(localized: "Look at the Weeks"), symbol: Symbol.calendar) { presenter.onWeeksPressed() }
    }

    private func reason(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(spacing: Spacing.l) {
            Image(systemName: symbol).plateFont(.plateTitle).frame(width: ControlSize.icon).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(verbatim: title).plateFont(.plateTitle)
                Text(verbatim: detail).plateFont(.detail).foregroundStyle(.inkSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
