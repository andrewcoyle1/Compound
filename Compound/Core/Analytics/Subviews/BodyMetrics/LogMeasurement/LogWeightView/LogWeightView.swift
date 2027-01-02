//
//  LogWeightView.swift
//  Compound
//
//  Created by Andrew Coyle on 20/10/2025.
//

import SwiftUI

/// A weigh-in, on the ruler that starts from the last one.
struct LogWeightView: View {

    @State var presenter: LogWeightPresenter

    var body: some View {
        DatedReading(
            title: String(localized: "Log Weight"),
            units: [UnitOfWeight.kilograms, .pounds],
            unitName: presenter.name(of:),
            scale: presenter.scale,
            lastTime: presenter.lastTime,
            isSet: presenter.isSet,
            isSaving: presenter.isLoading,
            isExtraRight: presenter.isBodyFatRight,
            value: $presenter.value,
            unit: $presenter.unit,
            date: $presenter.selectedDate,
            onClose: { presenter.onDismissPressed() },
            onSave: { Task { await presenter.saveWeight() } },
            extra: { bodyFat }
        )
        .task { await presenter.loadInitialData() }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    /// Many scales give it with the weight. Left empty, nothing is logged for it.
    private var bodyFat: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            NumberField(String(localized: "Optional"), value: $presenter.bodyFat, unit: "%", label: String(localized: "Body Fat"))
                .frame(minHeight: ControlSize.row)
            if !presenter.isBodyFatRight {
                Text("Between \(BodyFat.words(BodyFat.range.lowerBound)) and \(BodyFat.words(BodyFat.range.upperBound))").plateFont(.detail).foregroundStyle(.inkSecondary)
            } else if let last = presenter.lastBodyFat {
                Text("\(last) last time").plateFont(.detail).foregroundStyle(.inkSecondary)
            }
        }
        .padding(.horizontal, PlateMetrics.padding)
        .padding(.vertical, Spacing.s)
        .plateSurface()
    }
}

extension CoreBuilder {
    func logWeightView(router: AnyRouter, date: Date = Date()) -> some View {
        LogWeightView(
            presenter: LogWeightPresenter(interactor: interactor, router: CoreRouter(router: router, builder: self), date: date)
        )
    }
}

extension CoreRouter {
    func showLogWeightView() {
        // Half a screen hid the keypad's last row behind Save.
        router.showScreen(.sheetConfig(config: .full)) { router in
            builder.logWeightView(router: router)
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    RouterView { router in
        builder.logWeightView(router: router)
    }
    
}
