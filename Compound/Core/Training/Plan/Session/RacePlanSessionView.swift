//
//  RacePlanSessionView.swift
//  Compound
//

import SwiftUI

struct RacePlanSessionView: View {
    @State var presenter: RacePlanSessionPresenter

    var body: some View {
        PlanPage(title: "", subtitle: "") {
            if let planned = presenter.planned {
                session(planned)
            } else {
                StageMessage(String(localized: "This session isn’t in your week any more."))
            }
        }
        .toolbar { toolbarContent }
        .footActions { foot }
        .onAppear { presenter.onViewAppear() }
    }

    @ViewBuilder
    private func session(_ planned: PlanMatches.Planned) -> some View {
        let session = planned.session
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: presenter.title(of: session)).plateFont(.detailStrong).foregroundStyle(.inkSecondary)
            HeadlineFigure(value: presenter.wording.length(session.minutes), unit: session.minutes < 60 ? "min" : nil)
                .accessibilityLabel(Text(verbatim: presenter.wording.spoken(session.minutes)))
            Text(verbatim: presenter.workout?.name.title ?? "").plateFont(.title).accessibilityAddTraits(.isHeader)
        }
        if planned.done != nil {
            ProgressNote(symbol: Symbol.success, title: String(localized: "Done"), detail: String(localized: "It counts toward your week."))
        } else if planned.isSkipped {
            ProgressNote(symbol: Symbol.skip, title: String(localized: "Left out"), detail: String(localized: "Nothing is made up later."))
        }
        if let workout = presenter.workout {
            VStack(alignment: .leading, spacing: Spacing.m) {
                WorkoutShape(workout: workout)
                VStack(spacing: 0) {
                    ForEach(presenter.steps(of: session)) { step in
                        if step.id > 0 { Divider() }
                        PlanStepRow(step: step)
                    }
                }
            }
            .padding(Spacing.l)
            .plateSurface()
        }
        if let zones = presenter.zones(of: session) {
            ProgressNote(symbol: Symbol.info, title: zones.title, detail: zones.detail, method: .planZones)
        }
    }

    @ViewBuilder
    private var foot: some View {
        if presenter.planned?.done != nil {
            Button("Not Done After All", systemImage: Symbol.undo) { Task { await presenter.onNotDonePressed() } }
                .buttonStyle(.plateQuietWide)
                .disabled(presenter.isSaving)
        } else if presenter.canFinish || presenter.canMove {
            PlateButtonPair {
                if presenter.canFinish {
                    Button { Task { await presenter.onDonePressed() } } label: {
                        Label(
                            presenter.isTest ? String(localized: "Enter the Result") : String(localized: "Mark as Done"),
                            systemImage: presenter.isTest ? Symbol.nextField : Symbol.selected
                        )
                    }
                    .buttonStyle(.platePrimaryWide)
                    .disabled(presenter.isSaving)
                }
                if presenter.canMove {
                    Button("Move") { presenter.onMovePressed() }.buttonStyle(.plateQuietWide)
                }
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        if let planned = presenter.planned, planned.done == nil {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { Task { await presenter.onLeaveOutPressed() } } label: {
                        Label(
                            planned.isSkipped ? String(localized: "Put It Back") : String(localized: "Leave It Out"),
                            systemImage: planned.isSkipped ? Symbol.undo : Symbol.skip
                        )
                    }
                } label: {
                    Label("More", systemImage: Symbol.more)
                }
            }
        }
    }
}

/// "3 × 8 min", what to hold, and what it is.
private struct PlanStepRow: View {
    let step: PlanWording.Step

    @ScaledMetric(relativeTo: .headline) private var amountWidth: CGFloat = 92

    var body: some View {
        AdaptiveStack(spacing: Spacing.m) {
            Text(verbatim: step.amount).plateFont(.figureMini).frame(minWidth: amountWidth, alignment: .leading)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: step.target).plateFont(.plateTitle)
                Text(verbatim: step.detail).plateFont(.note).foregroundStyle(.inkSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, Spacing.s)
        .frame(minHeight: PlateMetrics.actionWide)
        .accessibilityElement(children: .combine)
    }
}

#Preview("A ride") { SessionPreview { $0.session.kind == .ride } }
#Preview("A swim") { SessionPreview { $0.session.kind == .swim } }

private struct SessionPreview: View {
    let isShown: (PlanMatches.Planned) -> Bool

    var body: some View {
        let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
        if let plan = builder.interactor.racePlan, let week = plan.weeks.dropFirst(5).first,
           let planned = builder.interactor.shownWeek(week, of: plan).matches.planned.first(where: isShown) {
            RouterView { builder.racePlanSessionView(router: $0, delegate: RacePlanSessionDelegate(weekId: week.id, index: planned.index)) }
        }
    }
}
