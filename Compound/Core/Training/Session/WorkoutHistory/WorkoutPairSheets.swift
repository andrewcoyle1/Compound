//
//  WorkoutPairSheets.swift
//  Compound
//

import SwiftUI

/// "The same one twice?" or "One workout?"
struct WorkoutPairSheet: View {
    let presenter: WorkoutHistoryPresenter
    let pair: WorkoutPair

    @State private var keptId: String?

    private var kept: WorkoutSessionModel { keptId == pair.emptier.id ? pair.emptier : pair.fuller }

    var body: some View {
        SheetFrame(detents: [.large]) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(verbatim: presenter.pairTitle(pair)).plateFont(.title).accessibilityAddTraits(.isHeader)
                Text(verbatim: presenter.pairDetail(pair)).plateFont(.body).foregroundStyle(.inkSecondary)
            }
            switch pair.kind {
            case .twice: twice
            case .parts: parts
            }
        }
        .footActions {
            switch pair.kind {
            case .twice:
                Button("Keep \(kept.name), \(kept.loggedSetCount) sets") { Task { await presenter.onKeepOnePressed(pair, keeping: kept) } }
                    .buttonStyle(.platePrimaryWide)
                Button("They’re Two Workouts") { presenter.onKeepApartPressed(pair) }.buttonStyle(PlateCanvasStyle())
            case .parts:
                Button("Join Them", systemImage: Symbol.selected) { Task { await presenter.onJoinPressed(pair) } }
                    .buttonStyle(.platePrimaryWide)
                Button("Keep Them Apart") { presenter.onKeepApartPressed(pair) }.buttonStyle(PlateCanvasStyle())
            }
        }
        .sensoryFeedback(.selection, trigger: keptId)
    }

    @ViewBuilder
    private var twice: some View {
        PlateGrid {
            ForEach([pair.first, pair.second]) { session in
                ChoicePlate(title: session.name, detail: detail(of: session), symbol: Symbol.workout, isPicked: session.id == kept.id) {
                    keptId = session.id
                }
            }
        }
        ProgressNote(
            symbol: Symbol.undo,
            title: String(localized: "The other one can come back"),
            detail: String(localized: "It waits in Past Workouts on this phone for 30 days.")
        )
    }

    @ViewBuilder
    private var parts: some View {
        PlateGrid {
            part(String(localized: "Part 1"), pair.first)
            part(String(localized: "Part 2"), pair.second)
        }
        let whole = pair.joined
        let length = WorkoutSessionDetailPresenter.lengthText
        ProgressNote(
            symbol: Symbol.selected,
            title: String(localized: "Together: \(whole.loggedSetCount) sets, \(length(whole.activeDuration ?? 0))"),
            detail: String(localized: "The \(length(pair.breakBetween)) between don’t count.")
        )
        if pair.first.stravaActivityId != nil, pair.second.stravaActivityId != nil {
            ProgressNote(symbol: Symbol.info, title: String(localized: "Strava has both"), detail: String(localized: "Delete the second part there."))
        }
    }

    private func part(_ title: String, _ session: WorkoutSessionModel) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text(verbatim: title).plateFont(.plateTitle)
            Text(verbatim: detail(of: session)).plateFont(.detail).foregroundStyle(.inkSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(PlateMetrics.padding)
        .plateSurface()
        .accessibilityElement(children: .combine)
    }

    private func detail(of session: WorkoutSessionModel) -> String {
        "\(presenter.span(of: session))\n\(String(localized: "\(session.loggedSetCount) sets"))"
    }
}

/// "2 You Deleted": each waits thirty days.
struct DeletedWorkoutsSheet: View {
    let presenter: WorkoutHistoryPresenter

    var body: some View {
        SheetFrame(detents: [.large]) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("Deleted Workouts").plateFont(.title).accessibilityAddTraits(.isHeader)
                Text("They wait on this phone, and go for good after 30 days.").plateFont(.body).foregroundStyle(.inkSecondary)
            }
            ForEach(presenter.deleted) { row($0) }
            ProgressNote(symbol: Symbol.cheer, title: String(localized: "Cheers don’t come back"))
        }
    }

    private func row(_ workout: DeletedWorkout) -> some View {
        AdaptiveStack(spacing: Spacing.s) {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: workout.session.name).plateFont(.plateTitle)
                Text("\(workout.session.dateCreated.formatted(.dateTime.month(.abbreviated).day())), \(workout.daysLeft(now: presenter.now)) days left")
                    .plateFont(.note)
                    .foregroundStyle(.inkSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button("Put Back", systemImage: Symbol.undo) { Task { await presenter.onPutBackPressed(workout) } }
                .buttonStyle(.plateQuiet)
        }
        .padding(PlateMetrics.padding)
        .plateSurface()
    }
}
