//
//  EnergyBalanceView.swift
//  Compound
//
//  Created by Cursor on 07/02/2026.
//

import SwiftUI

struct EnergyBalanceDelegate {
}

/// Eaten and burned on a beam that tips. A bar under it is a day or a week, and tips the beam its own way.
struct EnergyBalanceView: View {

    @State var presenter: EnergyBalancePresenter
    let delegate: EnergyBalanceDelegate

    var body: some View {
        PlanPage(title: String(localized: "Energy Balance"), subtitle: presenter.subtitle) {
            SegmentPills(
                options: EnergyBalancePresenter.Span.allCases,
                selection: Binding { presenter.span } set: { presenter.onSpanPicked($0) },
                title: \.name
            )
            if presenter.isFarUnder { farUnder } else { balance }
            bars
            if presenter.picked != nil {
                aboutPicked
            } else if presenter.isFarUnder {
                aboutFarUnder
            } else {
                aboutAll
            }
            if presenter.weekStart != nil {
                Button("Back to This Week") { presenter.onThisWeekPressed() }.buttonStyle(PlateCanvasStyle())
            }
        }
        .toolbar {
            AskCoachToolbarItem { presenter.onAskCoachPressed() }
            ToolbarItem(placement: .topBarTrailing) { MethodInfoButton(.energyBalance) }
        }
        .modifier(BalanceFoot(presenter: presenter))
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    // MARK: - The figure and the beam

    @ViewBuilder
    private var balance: some View {
        if let shown = presenter.shown {
            headline(presenter.whole(shown.gap), unit: presenter.unit(shown), caption: presenter.caption(shown))
            BalanceBeam(
                left: .init(name: String(localized: "Eaten"), value: presenter.whole(shown.eaten), amount: shown.eaten),
                right: .init(name: String(localized: "Burned"), value: presenter.whole(shown.burned), amount: shown.burned)
            )
        } else if presenter.picked != nil {
            StageTitle(title: String(localized: "Not counted"))
            Text(verbatim: presenter.missingText).plateFont(.body).foregroundStyle(.inkSecondary)
        } else {
            headline(
                presenter.fullDays.formatted(),
                unit: String(localized: "of \(BalanceLog.enough) full days"),
                caption: String(localized: "Then we show your balance")
            )
        }
    }

    private func headline(_ figure: String, unit: String, caption: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HeadlineFigure(value: figure, unit: unit)
            Text(verbatim: caption).plateFont(.body).foregroundStyle(.inkSecondary)
        }
        .accessibilityElement(children: .combine)
    }

    private var bars: some View {
        let bars = presenter.bars
        return BalanceBars(
            bars: bars.enumerated().compactMap { index, days in
                days.first.map { first in
                    BalanceBars.Bar(
                        id: first,
                        label: presenter.label(index, in: bars),
                        amount: presenter.stretch(ofBar: days)?.gap,
                        isPicked: first == presenter.picked,
                        spoken: presenter.spoken(days)
                    )
                }
            }
        ) { presenter.onBarPressed($0) }
        .padding(.vertical, Spacing.xs)
    }

    // MARK: - What it means

    @ViewBuilder
    private var aboutPicked: some View {
        if presenter.isOneDay {
            if let shown = presenter.shown, shown.gap > 0 {
                ProgressNote(
                    symbol: Symbol.calendar,
                    title: String(localized: "Nothing to make up for"),
                    detail: String(localized: "Tomorrow's target stays the same.")
                )
            }
            if presenter.canAskAboutPicked {
                ChoiceRow(
                    title: String(localized: "What did this day come to?"),
                    detail: String(localized: "add the rest, count it, or leave it out"),
                    symbol: Symbol.edit, isPicked: false
                ) { presenter.onAskPressed() }
            }
        } else {
            ChoiceRow(title: String(localized: "See Its Days"), symbol: Symbol.calendar, isPicked: false) { presenter.onItsDaysPressed() }
        }
    }

    @ViewBuilder
    private var aboutAll: some View {
        if presenter.whole == nil {
            ProgressNote(
                symbol: Symbol.duration,
                title: String(localized: "A few days can't say much"),
                detail: String(localized: "One big meal would tip it.")
            )
        }
        if presenter.isLearning { LearningNote(weighIns: presenter.estimate.weighInCount) }
        if let note = presenter.weightNote { row(note) }
        if let note = presenter.evenNote { row(note) }
        if let note = presenter.splitNote { row(note) }
        if presenter.showsAgainstPlan, let planned = presenter.plannedText {
            ChoiceRow(
                title: planned, detail: String(localized: "see it beside what you did"), symbol: Symbol.goal, isPicked: false
            ) { presenter.onAgainstPlanPressed() }
        }
        if let note = presenter.goalNote { row(note) }
        if presenter.goal == nil {
            ChoiceRow(
                title: String(localized: "Set a Goal"), detail: String(localized: "lose, hold or gain"), symbol: Symbol.goal, isPicked: false
            ) { presenter.onGoalPressed() }
        }
        ForEach(presenter.breakNotes) { row($0) }
        if presenter.disagreement != nil {
            ChoiceRow(
                title: String(localized: "The scale says otherwise"), detail: String(localized: "over the last 4 weeks"),
                symbol: Symbol.scaleWeight, isPicked: false
            ) { presenter.onDisagreementPressed() }
        }
    }

    private func row(_ note: EnergyBalancePresenter.Note) -> some View {
        ProgressNote(symbol: note.symbol, title: note.title, detail: note.detail, method: note.method)
    }

    // MARK: - Far too little

    @ViewBuilder
    private var farUnder: some View {
        StageTitle(title: String(localized: "That's a lot under"))
        if let whole = presenter.whole {
            Text("\(presenter.whole(whole.eaten)) eaten a day, against \(presenter.whole(whole.burned)) burned.")
                .plateFont(.body)
                .foregroundStyle(.inkSecondary)
        }
    }

    @ViewBuilder
    private var aboutFarUnder: some View {
        ProgressNote(
            symbol: "exclamationmark.triangle",
            title: String(localized: "Less than any plan would ask"),
            detail: String(localized: "We never set a target under \(Format.kcal(presenter.floorKcal)) a day."),
            method: .calorieFloor,
            isWarning: true
        )
        ProgressNote(symbol: Symbol.meal, title: String(localized: "Some food isn't logged"), detail: String(localized: "That happens a lot."))
        ProgressNote(
            symbol: Symbol.health, title: String(localized: "Talk to someone"),
            detail: String(localized: "A doctor or a dietitian, if you mean to eat this little.")
        )
    }
}

/// How far the burn is from being measured: a bead for each weigh-in it needs.
private struct LearningNote: View {
    let weighIns: Int

    private var needed: Int { ExpenditureEngine.Constants.minWeighIns }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            if weighIns < needed {
                HStack(spacing: Spacing.xs) {
                    ForEach(0..<needed, id: \.self) { place in
                        RoundedRectangle(cornerRadius: Radius.s, style: .continuous)
                            .fill(place < weighIns ? Color.doneMark : .quietFill)
                            .frame(height: Spacing.xl)
                    }
                }
                .accessibilityHidden(true)
            }
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    if weighIns < needed {
                        Text("\(weighIns) of \(needed) weigh-ins").plateFont(.plateTitle)
                        Text("Then we measure your burn instead.").plateFont(.detail).foregroundStyle(.inkSecondary)
                    } else {
                        Text("Still learning your burn").plateFont(.plateTitle)
                        Text("It takes three weeks, with most days logged in full.").plateFont(.detail).foregroundStyle(.inkSecondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                MethodInfoButton(.adaptiveExpenditure)
            }
        }
        .padding(Spacing.l)
        .plateSurface()
    }
}

private struct BalanceFoot: ViewModifier {
    let presenter: EnergyBalancePresenter

    func body(content: Content) -> some View {
        if presenter.isFarUnder {
            content.footAction(String(localized: "See Your Plan"), symbol: Symbol.goal) { presenter.onYourPlanPressed() }
        } else {
            content.footAction(presenter.actionTitle, symbol: Symbol.add) { presenter.onActionPressed() }
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)

    return RouterView { router in
        builder.energyBalanceView(router: router, delegate: EnergyBalanceDelegate())
    }
}

extension CoreBuilder {

    func energyBalanceView(router: AnyRouter, delegate: EnergyBalanceDelegate) -> some View {
        EnergyBalanceView(
            presenter: EnergyBalancePresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            delegate: delegate
        )
    }
}

extension CoreRouter {

    func showEnergyBalanceView(delegate: EnergyBalanceDelegate) {
        router.showScreen(.push) { router in
            builder.energyBalanceView(router: router, delegate: delegate)
        }
    }
}
