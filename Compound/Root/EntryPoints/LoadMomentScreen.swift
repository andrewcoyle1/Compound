//
//  LoadMomentScreen.swift
//  Compound
//
//  The workouts beside their usual, at one moment, for screenshots and previews: the same screens on the
//  plan and workouts made up for the Training tab.
//

import SwiftUI

/// Named by the launch argument that opens it, which `scripts/screenshots.sh` finds here.
enum LoadMoment: String, CaseIterable {
    case round = "STARTSCREEN_LOAD_ROUND"
    case picked = "STARTSCREEN_LOAD_PICKED"
    case kilos = "STARTSCREEN_LOAD_KILOS"
    case minutes = "STARTSCREEN_LOAD_MINUTES"
    case easy = "STARTSCREEN_LOAD_EASY"
    case first = "STARTSCREEN_LOAD_FIRST"
    case noPlan = "STARTSCREEN_LOAD_NO_PLAN"
    case counts = "STARTSCREEN_LOAD_COUNTS"
    case year = "STARTSCREEN_LOAD_YEAR"

    var training: TrainingMoment {
        switch self {
        case .round, .picked, .kilos, .minutes, .counts, .year: .longRound
        case .easy: .easyRound
        case .first: .firstDay
        case .noPlan: .noPlan
        }
    }
}

struct LoadMomentScreen: View {
    let builder: CoreBuilder
    let router: AnyRouter
    let moment: LoadMoment

    @State private var presenter: WorkoutPresenter?

    var body: some View {
        if let presenter {
            switch moment {
            case .counts: WhatCountsView(presenter: presenter)
            case .year: WorkoutYearView(presenter: presenter)
            default: WorkoutView(presenter: presenter, delegate: WorkoutDelegate())
            }
        } else {
            ProgressView().task { open() }
        }
    }

    private func open() {
        let sample = TrainingSample(base: builder.interactor, moment: moment.training)
        let coreRouter = CoreRouter(router: router, builder: builder)
        let presenter = WorkoutPresenter(
            interactor: sample, router: coreRouter, plan: ActiveMesocyclePresenter(interactor: sample, router: coreRouter)
        )
        switch moment {
        case .kilos: presenter.onMeasurePicked(.kilos)
        case .minutes: presenter.onMeasurePicked(.minutes)
        case .picked: presenter.page(presenter.log).done.first.map(presenter.onRowPressed)
        default: break
        }
        self.presenter = presenter
    }
}

#Preview("A round") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { LoadMomentScreen(builder: builder, router: $0, moment: .picked) }
}
