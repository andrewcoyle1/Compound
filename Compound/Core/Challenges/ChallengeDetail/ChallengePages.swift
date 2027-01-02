//
//  ChallengePages.swift
//  Compound
//
//  What a challenge's screen shows besides the race: being asked, the bar everyone fills, and the full bar.
//

import SwiftUI

/// Somebody asks. Nothing starts, and nobody hears anything, until a button is pressed.
struct ChallengeAskedPage: View {
    let presenter: ChallengeDetailPresenter

    var body: some View {
        AskedHeader(
            faces: [AskedHeader.Face(
                id: presenter.challenge.ownerId, name: presenter.ownerName, imageUrl: presenter.owner?.profileImageNameCalculated,
                hue: presenter.bar.hue(of: presenter.challenge.ownerId)
            )],
            title: presenter.askedTitle,
            detail: presenter.askedDetail
        )
        if presenter.challenge.isTogether {
            SharedBarView(bar: presenter.bar)
        }
        if presenter.isOver {
            ProgressNote(
                symbol: Symbol.calendar, title: String(localized: "This one has ended"),
                detail: String(localized: "You can start one of your own.")
            )
        } else {
            notes
        }
    }

    @ViewBuilder
    private var notes: some View {
        let company = presenter.askedCompany
        ProgressNote(symbol: Symbol.friends, title: company.title, detail: company.detail)
        ProgressNote(symbol: Symbol.calendar, title: presenter.startsAndEnds, detail: String(localized: "Workouts from now on count."))
        ProgressNote(
            symbol: Symbol.locked, title: String(localized: "No is fine"),
            detail: String(localized: "\(presenter.ownerName) isn’t told. You can leave later, too.")
        )
    }
}

/// One target, a plate for each workout, and everyone's face without a count.
struct ChallengeTogetherPage: View {
    let presenter: ChallengeDetailPresenter

    var body: some View {
        let bar = presenter.bar
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Figure(
                bar.plates.count.formatted(), unit: String(localized: "of \(bar.total) workouts"),
                font: .figureHuge, unitColor: .inkPrimary
            )
            .contentTransition(.numericText())
            Text(verbatim: presenter.standing).plateFont(.detail).foregroundStyle(.inkSecondary)
        }
        .accessibilityElement(children: .combine)
        SharedBarView(bar: bar)
        BarFaces(people: presenter.people, onPick: presenter.onPersonPressed)
        if presenter.isOver {
            ProgressNote(
                symbol: Symbol.challenge, title: presenter.shortNote,
                detail: String(localized: "Each of them counted for your own week, too.")
            )
        } else if let note = presenter.waitingNote {
            ProgressNote(symbol: Symbol.waiting, title: note.title, detail: note.detail)
        } else {
            ProgressNote(
                symbol: Symbol.friends, title: String(localized: "Nobody is ranked here"),
                detail: String(localized: "Each plate has its color. There is no count beside a name.")
            )
        }
        if let note = presenter.reachNote {
            ProgressNote(symbol: Symbol.streak, title: note.title, detail: note.detail)
        }
    }
}

/// The bar is full, and who filled it.
struct ChallengeFilledPage: View {
    let presenter: ChallengeDetailPresenter

    var body: some View {
        VStack(spacing: Spacing.l) {
            ChallengePlate(count: presenter.challenge.targetSessions, word: String(localized: "together"), isNew: presenter.isNew)
            SharedBarView(bar: presenter.bar)
            VStack(spacing: Spacing.xs) {
                Text("You filled the bar").plateFont(.footFigure).accessibilityAddTraits(.isHeader)
                Text(verbatim: presenter.filledBy).plateFont(.body).foregroundStyle(.inkSecondary)
            }
            .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Spacing.xxl)
    }
}

/// What a finished challenge is worth, as a plate. `isNew` drops it in.
struct ChallengePlate: View {
    let count: Int
    let word: String
    let isNew: Bool

    private static let size: CGFloat = 200

    var body: some View {
        PressedPlate(count: count, word: word, size: Self.size)
            .spinsToRest(isNew)
            .burstsPlates(isNew, after: SpinningPlate.length)
            .id(isNew)
    }
}
