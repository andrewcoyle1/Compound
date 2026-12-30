//
//  SetUpStage.swift
//  Compound
//

import SwiftUI

/// Five plates to put on, in any order, each saying what it is good for. None is needed to log.
struct SetUpStage: View {
    let presenter: TodayPresenter

    var body: some View {
        if let setUp = presenter.setUp {
            if setUp.isLoaded {
                loaded(setUp)
            } else {
                plates(setUp, shown: presenter.shownPlate(of: setUp))
            }
        }
    }

    private func plates(_ setUp: SetUpProgress, shown plate: SetUpPlate) -> some View {
        let isDone = setUp.done.contains(plate)
        return Stage {
            Text(verbatim: setUp.words)
                .plateFont(.title)
                .accessibilityAddTraits(.isHeader)
            LoadedBar(plates: setUp.plates, picked: plate.id) { presenter.onPlatePicked($0) }
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                HStack(spacing: Spacing.xs) {
                    if isDone { Image(systemName: Symbol.selected).accessibilityLabel("Done") }
                    Text(verbatim: plate.name)
                }
                .plateFont(.detailStrong)
                .foregroundStyle(.inkSecondary)
                Text(verbatim: plate.question).plateFont(.figure)
                StageMessage(plate.reason)
            }
            .accessibilityElement(children: .combine)
        } actions: {
            VStack(spacing: Spacing.s) {
                if isDone {
                    Button("Change It") { presenter.onSetUpPressed(plate) }
                        .buttonStyle(.plateQuietWide)
                } else {
                    Button { presenter.onSetUpPressed(plate) } label: {
                        Label { Text(verbatim: plate.action) } icon: { Image(systemName: Symbol.add) }
                    }
                    .buttonStyle(.platePrimaryStage)
                    .accessibilityIdentifier("SetUp.\(plate.eventName)")
                }
                Button("Not Now") { presenter.onSetUpLaterPressed() }
                    .buttonStyle(PlateCanvasStyle())
                    .accessibilityIdentifier("SetUp.later")
            }
        }
    }

    private func loaded(_ setUp: SetUpProgress) -> some View {
        Stage {
            StageTitle(title: String(localized: "Bar loaded"))
            LoadedBar(plates: setUp.plates)
            StageMessage(String(localized: "From here you only log. The app does the sums."))
            StageRows(rows: presenter.loadedRows)
        } actions: {
            Button("Go to My Day", systemImage: Symbol.nextField) { Task { await presenter.onSetUpDonePressed() } }
                .buttonStyle(.platePrimaryStage)
                .accessibilityIdentifier("SetUp.done")
        }
    }
}
