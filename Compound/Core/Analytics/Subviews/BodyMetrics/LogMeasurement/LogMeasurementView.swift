//
//  LogMeasurementView.swift
//  Compound
//
//  Created by Andrew Coyle on 21/09/2026.
//

import SwiftUI

/// One place on the tape, on any day.
struct LogMeasurementView: View {

    @State var presenter: LogMeasurementPresenter

    var body: some View {
        DatedReading(
            title: presenter.kind.localizedName,
            units: [UnitOfLength.centimeters, .inches],
            unitName: presenter.name(of:),
            scale: presenter.scale,
            lastTime: presenter.lastTime,
            isSet: presenter.isSet,
            isSaving: presenter.isLoading,
            value: $presenter.value,
            unit: $presenter.unit,
            date: $presenter.selectedDate,
            onClose: { presenter.onDismissPressed() },
            onSave: { Task { await presenter.saveMeasurement() } },
            extra: { EmptyView() }
        )
        .task { await presenter.loadInitialData() }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }
}

extension CoreBuilder {
    func logMeasurementView(router: AnyRouter, kind: BodyMeasurementKind) -> some View {
        LogMeasurementView(
            presenter: LogMeasurementPresenter(
                kind: kind,
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            )
        )
    }
}

extension CoreRouter {
    func showLogMeasurementView(kind: BodyMeasurementKind) {
        showLogMeasurementView(kind: kind, onGone: { })
    }

    func showLogMeasurementView(kind: BodyMeasurementKind, onGone: @escaping () -> Void) {
        // Half a screen hid the keypad's last row behind Save.
        router.showScreen(.sheetConfig(config: .full), onDidDismiss: onGone) { router in
            builder.logMeasurementView(router: router, kind: kind)
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    RouterView { router in
        builder.logMeasurementView(router: router, kind: .waist)
    }
}
