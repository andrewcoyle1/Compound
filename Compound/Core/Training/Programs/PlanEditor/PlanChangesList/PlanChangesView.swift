//
//  PlanChangesView.swift
//  Compound
//

import SwiftUI

/// Everything that differs from the saved plan, each with its own way back.
struct PlanChangesView: View {
    @State var presenter: PlanChangesPresenter

    private var editor: PlanEditor { presenter.editor }

    var body: some View {
        PlanPage(title: String(localized: "What Changes"), subtitle: String(localized: "nothing is saved yet")) {
            ForEach(editor.changes) { change in row(change) }
            PlanTwinRows(editor: editor)
            ProgressNote(
                symbol: Symbol.duration,
                title: presenter.startText,
                detail: String(localized: "What you already did stays as you did it.")
            )
        }
        .footAction(String(localized: "Save \(editor.changes.count) Changes"), symbol: Symbol.selected, isEnabled: editor.canSave) {
            Task { await presenter.onSavePressed() }
        }
        .reducedMotionAnimation(.plate, value: editor.changes)
        .onAppear { presenter.onViewAppear() }
    }

    private func row(_ change: PlanChange) -> some View {
        HStack(spacing: Spacing.m) {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: change.title).plateFont(.plateTitle)
                Text(verbatim: change.now).plateFont(.figureSmall)
                Text(verbatim: change.detail).plateFont(.detail).foregroundStyle(.inkSecondary).lineLimit(3)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            Button("Undo") { presenter.onUndoPressed(change) }
                .buttonStyle(.plateQuiet)
                .accessibilityLabel("Undo \(change.title)")
        }
        .padding(PlateMetrics.padding)
        .plateSurface()
    }
}

extension CoreBuilder {
    func planChangesView(router: AnyRouter, delegate: PlanEditorDelegate) -> some View {
        PlanChangesView(presenter: PlanChangesPresenter(
            interactor: interactor,
            router: CoreRouter(router: router, builder: self),
            delegate: delegate
        ))
    }
}

extension CoreRouter {
    func showPlanChangesView(delegate: PlanEditorDelegate) {
        router.showScreen(.push) { router in
            builder.planChangesView(router: router, delegate: delegate)
        }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    let editor = PlanEditor(interactor: builder.interactor, plan: .mock, isNew: false)
    RouterView { router in
        builder.planChangesView(router: router, delegate: PlanEditorDelegate(editor: editor))
            .task { editor.stepRounds(1) }
    }
}
