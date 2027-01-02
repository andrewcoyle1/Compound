//
//  WhoSees.swift
//  Compound
//
//  Who sees one workout: friends, or only its author.
//

import SwiftUI

extension WorkoutSessionDetailPresenter {

    var canKeepPrivate: Bool { interactor.canKeepWorkoutsPrivate }

    func onWhoSeesPressed() {
        interactor.playHaptic(option: .selection)
        fixing.sheet = .whoSees
    }

    /// Changes the newest copy, so that a fix made here stays. The screen shows it at once, and a save that
    /// fails puts it back.
    func onSaveWhoSeesPressed(isKept: Bool, session: Binding<WorkoutSessionModel>) {
        fixing.sheet = nil
        let before = newestCopy(of: session.wrappedValue)
        guard isAuthor(sessionAuthorId: before.authorId), isKept != (session.wrappedValue.isKeptPrivate == true) else { return }
        var after = before
        after.isKeptPrivate = isKept ? true : nil
        session.wrappedValue = after
        Task {
            do {
                try await interactor.setKeptPrivate(isKept, after)
                noteSaved(after)
                interactor.playHaptic(option: .success)
            } catch {
                session.wrappedValue = before
                interactor.playHaptic(option: .error)
                router.showAlert(title: String(localized: "Unable to Change Who Sees It"), error: error)
            }
        }
    }
}

/// Over Done on the summary: who sees the workout just finished, and the way to change it.
struct WhoSeesRow: View {
    let isKeptPrivate: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.m) {
                Image(systemName: isKeptPrivate ? Symbol.locked : Symbol.friends)
                    .plateFont(.plateTitle)
                    .symbolColumn()
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text(isKeptPrivate ? "Only you see this one" : "Friends see this one").plateFont(.plateTitle)
                    Text(isKeptPrivate ? "it still counts for your week" : "people who follow you")
                        .plateFont(.note)
                        .foregroundStyle(.inkSecondary)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: Spacing.s)
                Text("Change").plateFont(.action)
            }
            .frame(minHeight: PlateMetrics.target)
            .contentShape(.rect)
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("SessionDetail.whoSees")
    }
}

struct WhoSeesSheet: View {
    let presenter: WorkoutSessionDetailPresenter
    @Binding var session: WorkoutSessionModel

    @State private var picked: Bool?

    var body: some View {
        let isKept = picked ?? (session.isKeptPrivate == true)
        SheetFrame {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("Who sees this one?").plateFont(.title).accessibilityAddTraits(.isHeader)
                Text(verbatim: "\(session.name), \(session.dateCreated.formatted(date: .abbreviated, time: .omitted))")
                    .plateFont(.detail)
                    .foregroundStyle(.inkSecondary)
            }
            ChoiceRow(
                title: String(localized: "Friends"), detail: String(localized: "people who follow you, and your bar"),
                symbol: Symbol.friends, isPicked: !isKept
            ) { picked = false }
            ChoiceRow(
                title: String(localized: "Only Me"), detail: String(localized: "it still counts for your week and streak"),
                symbol: Symbol.locked, isPicked: isKept
            ) { picked = true }
            if isKept, session.isKeptPrivate != true {
                Text("Cheers on it go, and a friend who already saw it has seen it.").plateFont(.note).foregroundStyle(.inkSecondary)
            }
        }
        .footAction(String(localized: "Save"), symbol: Symbol.selected) { presenter.onSaveWhoSeesPressed(isKept: isKept, session: $session) }
        .sensoryFeedback(.selection, trigger: picked)
    }
}

#Preview {
    VStack(spacing: Spacing.l) {
        WhoSeesRow(isKeptPrivate: false) { }
        WhoSeesRow(isKeptPrivate: true) { }
    }
    .padding()
    .background(Color.surface)
}
