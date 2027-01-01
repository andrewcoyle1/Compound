//
//  PastRunsView.swift
//  Compound
//

import SwiftUI

/// Runs, rides and swims in Past Workouts, a month at a time. Each opens where it stands: there is nothing in it to edit.
struct PastRunsList: View {
    let presenter: PastRunsPresenter
    let month: Date
    /// "It was another workout": the lift's start, to add it to the workouts logged here.
    let onAddLift: ((Date) -> Void)?

    var body: some View {
        let entries = presenter.entries(in: month)
        ForEach(entries) { entry in
            row(entry)
        }
        if entries.isEmpty {
            Text("No runs, rides or swims this month")
                .plateFont(.body)
                .foregroundStyle(.inkSecondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, Spacing.l)
        } else {
            Text("\(presenter.count(of: entries)) runs, rides and swims")
                .plateFont(.detail)
                .foregroundStyle(.inkSecondary)
        }
        Button { presenter.onWhoSeesPressed() } label: {
            ProgressNote(
                symbol: Symbol.health,
                title: String(localized: "From Apple Health"),
                detail: String(localized: "Only you see these.")
            )
        }
        .buttonStyle(.platePress)
    }

    private func row(_ entry: HealthActivityLog.Entry) -> some View {
        let isOpen = presenter.openId == entry.id
        let surface: PlateSurface = isOpen ? .picked : .surface
        return VStack(alignment: .leading, spacing: Spacing.m) {
            Button { presenter.onEntryPressed(entry) } label: {
                AdaptiveStack(spacing: Spacing.s) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: presenter.title(entry.activity)).plateFont(.plateTitle)
                        Text(verbatim: presenter.day(entry.activity)).plateFont(.note).foregroundStyle(surface.softInk)
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(verbatim: presenter.figure(entry.activity)).plateFont(.figureSmall)
                }
                .contentShape(.rect)
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isOpen ? .isSelected : [])
            if isOpen { details(entry) }
        }
        .padding(PlateMetrics.padding)
        .plateSurface(surface)
    }

    @ViewBuilder private func details(_ entry: HealthActivityLog.Entry) -> some View {
        Text(verbatim: presenter.detail(entry.activity)).plateFont(.detail)
        if !entry.copies.isEmpty {
            note(
                String(localized: "Saved twice, shown once"),
                detail: String(localized: "The same start, and nearly the same length."),
                action: apartTitle(entry.activity.kind)
            ) { presenter.onApartPressed(entry) }
        }
        if entry.activity.kind == .lift {
            if let name = entry.loggedAs {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text("This looks like \(name)").plateFont(.plateTitle)
                    Text("You logged it here, so we don’t add it again.").plateFont(.detail)
                }
                .accessibilityElement(children: .combine)
            } else if let onAddLift {
                note(
                    String(localized: "Not logged here"),
                    detail: String(localized: "It counts once it is one of your workouts."),
                    action: String(localized: "Add It to Your Workouts")
                ) { onAddLift(entry.activity.start) }
            }
        }
    }

    private func apartTitle(_ kind: HealthActivity.Kind) -> String {
        switch kind {
        case .ride: String(localized: "They’re Two Rides")
        case .swim: String(localized: "They’re Two Swims")
        case .run, .lift: String(localized: "They’re Two Runs")
        }
    }

    private func note(_ title: String, detail: String, action: String, onPressed: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(verbatim: title).plateFont(.plateTitle)
                Text(verbatim: detail).plateFont(.detail)
            }
            .accessibilityElement(children: .combine)
            // On a black plate, where the quiet gray one can't be read.
            Button(action, action: onPressed).buttonStyle(PickStyle(isPicked: false))
        }
    }
}

/// What stands in place of the list: not connected, none yet, or nothing coming in.
struct PastRunsState: View {
    let presenter: PastRunsPresenter

    var body: some View {
        switch presenter.stage {
        case .connect: connect
        case .loading: ProgressView().controlSize(.large).frame(maxWidth: .infinity).padding(.vertical, Spacing.xxl)
        case .none:
            heading("No Runs Yet", detail: "Your next one lands here by itself.")
            ProgressNote(
                symbol: Symbol.health,
                title: String(localized: "From Apple Health"),
                detail: String(localized: "Your watch, or any running app that saves there.")
            )
        case .stopped: stopped
        case .failed:
            heading("Couldn’t Read Apple Health", detail: "Your runs are still there.")
            Button("Try Again") { Task { await presenter.read() } }.buttonStyle(.plateQuiet)
        case .list: EmptyView()
        }
    }

    @ViewBuilder private var connect: some View {
        heading("Bring Your Runs", detail: "They sit beside your workouts, for you only.")
        ProgressNote(
            symbol: Symbol.locked,
            title: String(localized: "Read on this phone"),
            detail: String(localized: "We don’t upload them.")
        )
        ProgressNote(
            symbol: "arrow.up.right",
            title: String(localized: "Strava gets workouts, that’s all"),
            detail: String(localized: "We send yours there. We take nothing back.")
        )
    }

    @ViewBuilder private var stopped: some View {
        if let day = presenter.lastSeenWords {
            heading("No Runs Are Coming In", detail: "The last one was on \(day).")
        } else {
            heading("No Runs Are Coming In", detail: "")
        }
        ProgressNote(
            symbol: Symbol.warning,
            title: String(localized: "Reading may be off in Health"),
            detail: String(localized: "iOS doesn’t tell us.")
        )
        ProgressNote(
            symbol: Symbol.selected,
            title: String(localized: "Your workouts are all here"),
            detail: String(localized: "\(presenter.workoutCount) of them")
        )
        Button("Open Health") { presenter.onOpenHealthPressed() }.buttonStyle(.plateQuiet)
    }

    private func heading(_ title: LocalizedStringKey, detail: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(title).plateFont(.title).accessibilityAddTraits(.isHeader)
            Text(detail).plateFont(.body).foregroundStyle(.inkSecondary)
        }
        .padding(.top, Spacing.l)
    }
}

/// "Only you see these": who doesn't, and why.
struct RunsWhoSeesSheet: View {
    var body: some View {
        SheetFrame {
            Text("Only You See These").plateFont(.title).accessibilityAddTraits(.isHeader)
            ProgressNote(title: String(localized: "Your friends"), detail: String(localized: "see workouts, never these"))
            if CoachAccess.isReleased {
                ProgressNote(title: String(localized: "The coach"), detail: String(localized: "can’t read them"))
            }
            ProgressNote(title: String(localized: "Shared cards"), detail: String(localized: "leave them out"))
            Text("They stay on this phone.").plateFont(.detail).foregroundStyle(.inkSecondary)
        }
    }
}

#Preview("Who sees") {
    RunsWhoSeesSheet()
}
