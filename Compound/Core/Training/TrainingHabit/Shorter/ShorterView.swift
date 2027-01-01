//
//  ShorterView.swift
//  Compound
//

import SwiftUI

/// Not the day for all of it: ten minutes, tomorrow, or skip it. It shares the workout card's presenter.
struct ShorterView: View {
    let presenter: TodaysWorkoutCardPresenter
    let onPutOff: () -> Void

    var body: some View {
        PlanPage(title: "", subtitle: "") {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("Not the day for all of it?").plateFont(.title).accessibilityAddTraits(.isHeader)
                if presenter.offersSmallStart {
                    Text("Ten minutes still makes it a day you trained.").plateFont(.body).foregroundStyle(.inkSecondary)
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

    private var name: String { presenter.todaysWorkoutTemplate?.name ?? "" }

    private func title(_ choice: TodaysWorkoutCardPresenter.ShorterChoice) -> String {
        switch choice {
        case .tenMinutes: String(localized: "10 minutes")
        case .tomorrow: String(localized: "Tomorrow instead")
        case .skip: String(localized: "Skip this one")
        }
    }

    private func detail(_ choice: TodaysWorkoutCardPresenter.ShorterChoice) -> String? {
        switch choice {
        case .tenMinutes: String(localized: "\(Format.sets(Double(presenter.setCounts?.small ?? 0))), and it counts")
        case .tomorrow: String(localized: "\(name) waits")
        case .skip: presenter.workoutAfterName.map { String(localized: "\($0) is next") }
        }
    }

    private func symbol(_ choice: TodaysWorkoutCardPresenter.ShorterChoice) -> String {
        switch choice {
        case .tenMinutes: Symbol.rest
        case .tomorrow: Symbol.moveLater
        case .skip: Symbol.skip
        }
    }

    private var action: String {
        switch presenter.shorterChoice {
        case .tenMinutes: String(localized: "Start 10 Minutes")
        case .tomorrow: String(localized: "Move It to Tomorrow")
        case .skip: String(localized: "Skip \(name)")
        }
    }
}

extension CoreRouter {
    func showShorterView(presenter: TodaysWorkoutCardPresenter, onPutOff: @escaping () -> Void) {
        router.showScreen(.sheetConfig(config: .half)) { _ in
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
