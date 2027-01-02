//
//  RacePlanView.swift
//  Compound
//

import SwiftUI

struct RacePlanView: View {
    @State var presenter: RacePlanPresenter

    var body: some View {
        PlanPage(title: String(localized: "Your plan"), subtitle: "") {
            if let plan = presenter.plan {
                whole(plan)
            } else if presenter.hasUnreadablePlan {
                StageTitle(title: String(localized: "Your plan needs the newest Compound"))
                StageMessage(String(localized: "A newer version on another device wrote it. Update Compound here to read it."))
            } else {
                StageTitle(title: String(localized: "No plan yet"))
                StageMessage(String(localized: "Say what you train for and when, and it works out every week."))
            }
        }
        .toolbar { toolbarContent }
        .footActions { foot }
        .onAppear { presenter.onViewAppear() }
    }

    @ViewBuilder
    private func whole(_ plan: RacePlan) -> some View {
        let place = presenter.place(in: plan)
        if let toGo = presenter.toGo(in: plan) {
            AdaptiveStack(verticalAlignment: .firstTextBaseline, spacing: Spacing.s) {
                Text(verbatim: toGo.figure).plateFont(.figureHuge)
                Text(verbatim: toGo.words).plateFont(.title)
            }
            .accessibilityElement(children: .combine)
        } else {
            StageTitle(title: presenter.overTitle(of: plan))
        }
        if presenter.offersNewPlan {
            TodayLinkPlate(title: String(localized: "A plan that fits better?"), detail: String(localized: "See what would change")) {
                presenter.onProposalPressed()
            } leading: {
                TodayLinkSymbol(symbol: Symbol.racePlan)
            }
        }
        SeasonBars(weeks: plan.weeks.map(\.week), races: presenter.races(in: plan), picked: place, wording: presenter.wording) {
            presenter.onPicked($0)
        }
        week(at: place, in: plan)
        ProgressNote(
            title: String(localized: "Written by fixed rules"),
            detail: String(localized: "The same answers always give the same plan."), method: plan.isForRace ? .racePlan : .planWithoutRace
        )
    }

    private func week(at place: Int, in plan: RacePlan) -> some View {
        let week = plan.weeks[place].week
        return VStack(spacing: Spacing.s) {
            HStack(spacing: Spacing.s) {
                Button("Week before", systemImage: Symbol.back) { presenter.onStep(-1, in: plan) }.disabled(place == 0)
                VStack(spacing: 0) {
                    Text("Week \(place + 1)").plateFont(.title).accessibilityAddTraits(.isHeader)
                    Text(verbatim: presenter.detail(of: week)).plateFont(.detail).foregroundStyle(.inkSecondary)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
                Button("Week after", systemImage: Symbol.forward) { presenter.onStep(1, in: plan) }.disabled(place == plan.weeks.count - 1)
            }
            .buttonStyle(PlateRoundStyle(size: PlateMetrics.actionStage))
            VStack(spacing: 0) {
                ValueRow(
                    name: plan.isForRace ? String(localized: "Swim, ride and run") : String(localized: "All together"),
                    value: presenter.wording.hours(week.minutes)
                )
                if presenter.shows(.ride, in: plan) { ValueRow(name: String(localized: "Long ride"), value: presenter.longest(.ride, in: week)) }
                if presenter.shows(.run, in: plan) { ValueRow(name: String(localized: "Long run"), value: presenter.longest(.run, in: week)) }
            }
        }
        .padding(Spacing.l)
        .plateSurface()
    }

    @ViewBuilder
    private var foot: some View {
        if let plan = presenter.plan {
            let place = presenter.place(in: plan)
            if presenter.toGo(in: plan) == nil {
                Button("Make My Next Plan", systemImage: Symbol.nextField) { presenter.onChangeAnswersPressed() }.buttonStyle(.platePrimaryWide)
            } else {
                Button { presenter.onOpenWeekPressed(in: plan) } label: {
                    Label(
                        presenter.isThisWeek(at: place, in: plan) ? String(localized: "Open This Week") : String(localized: "Open Week \(place + 1)"),
                        systemImage: Symbol.nextField
                    )
                }
                .buttonStyle(.platePrimaryWide)
            }
        } else if !presenter.hasUnreadablePlan {
            Button("Make a Plan", systemImage: Symbol.nextField) { presenter.onChangeAnswersPressed() }.buttonStyle(.platePrimaryWide)
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        if presenter.plan != nil {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Change My Answers", systemImage: Symbol.edit) { presenter.onChangeAnswersPressed() }
                    Divider()
                    Button("Stop This Plan", systemImage: Symbol.close, role: .destructive) { presenter.onStopPressed() }
                } label: {
                    Label("More", systemImage: Symbol.more)
                }
            }
        }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { builder.racePlanView(router: $0) }
}
