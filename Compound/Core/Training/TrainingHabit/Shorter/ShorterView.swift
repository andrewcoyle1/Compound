//
//  ShorterView.swift
//  Compound
//

import SwiftUI

/// Not the day for all of it: lighter, ten minutes, tomorrow, or skip it. It shares the workout card's presenter.
struct ShorterView: View {
    let presenter: TodaysWorkoutCardPresenter
    let onPutOff: () -> Void

    var body: some View {
        PlanPage(title: "", subtitle: "") {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("Not the day for all of it?").plateFont(.title).accessibilityAddTraits(.isHeader)
                if let counts {
                    Text(verbatim: counts).plateFont(.body).foregroundStyle(.inkSecondary)
                }
            }
            .padding(.top, Spacing.l)
            ForEach(presenter.shorterChoices, id: \.self) { choice in
                ChoiceRow(title: title(choice), detail: detail(choice), symbol: symbol(choice), isPicked: presenter.shorterChoice == choice) {
                    presenter.shorterChoice = choice
                }
            }
        }
        .footAction(action, symbol: presenter.shorterChoice == .tenMinutes ? Symbol.start : Symbol.selected) {
            presenter.onShorterConfirmed(onPutOff: onPutOff)
        }
    }

    /// What is still a day trained, of those on offer.
    private var counts: String? {
        switch (presenter.offersLighter, presenter.offersSmallStart) {
        case (true, true): String(localized: "Lighter or ten minutes still makes it a day you trained.")
        case (true, false): String(localized: "Lighter still makes it a day you trained.")
        case (false, true): String(localized: "Ten minutes still makes it a day you trained.")
        case (false, false): nil
        }
    }

    private var name: String { presenter.todaysWorkoutTemplate?.name ?? "" }

    private func title(_ choice: TodaysWorkoutCardPresenter.ShorterChoice) -> String {
        switch choice {
        case .lighter: String(localized: "Make it lighter")
        case .tenMinutes: String(localized: "10 minutes")
        case .tomorrow: String(localized: "Tomorrow instead")
        case .skip: String(localized: "Skip this one")
        }
    }

    private func detail(_ choice: TodaysWorkoutCardPresenter.ShorterChoice) -> String? {
        switch choice {
        case .lighter: presenter.lighterOfferText
        case .tenMinutes: String(localized: "\(Format.sets(Double(presenter.setCounts?.small ?? 0))), and it counts")
        case .tomorrow: String(localized: "\(name) waits")
        case .skip: presenter.workoutAfterName.map { String(localized: "\($0) is next") }
        }
    }

    private func symbol(_ choice: TodaysWorkoutCardPresenter.ShorterChoice) -> String {
        switch choice {
        case .lighter: Symbol.lighter
        case .tenMinutes: Symbol.rest
        case .tomorrow: Symbol.moveLater
        case .skip: Symbol.skip
        }
    }

    private var action: String {
        switch presenter.shorterChoice {
        case .lighter: String(localized: "Make It Lighter")
        case .tenMinutes: String(localized: "Start 10 Minutes")
        case .tomorrow: String(localized: "Move It to Tomorrow")
        case .skip: String(localized: "Skip \(name)")
        }
    }
}

extension CoreRouter {
    func showShorterView(presenter: TodaysWorkoutCardPresenter, onPutOff: @escaping () -> Void) {
        router.showScreen(.sheetConfig(config: .tall)) { _ in
            ShorterView(presenter: presenter, onPutOff: onPutOff)
        }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        let presenter = TodaysWorkoutCardPresenter(interactor: builder.interactor, router: CoreRouter(router: router, builder: builder))
        return ShorterView(presenter: presenter) { }.task { await presenter.loadTargets() }
    }
}
