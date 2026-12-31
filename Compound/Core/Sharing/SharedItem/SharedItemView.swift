//
//  SharedItemView.swift
//  Compound
//

import SwiftUI

struct SharedItemDelegate {
    let share: ShareModel
    let senderName: String
    /// Pushed when opened from inside the Notifications sheet, where the system Back button
    /// replaces its own Close. Sheeted everywhere else.
    var isPushed: Bool = false
}

/// A shared template or mesocycle, read-only, with the choice to copy it into the library.
struct SharedItemView: View {

    @State var presenter: SharedItemPresenter
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var payload: ShareModel.Payload { presenter.delegate.share.payload }

    var body: some View {
        PlanPage(title: payload.name, subtitle: String(localized: "\(presenter.delegate.senderName) shared this with you.")) {
            if presenter.isAnswered {
                ProgressNote(
                    symbol: presenter.status == .accepted ? Symbol.success : Symbol.close,
                    title: presenter.status == .accepted ? String(localized: "Added to your library") : String(localized: "Dismissed")
                )
            }
            ForEach(presenter.templates) { workout($0) }
        }
        .toolbar {
            if !presenter.delegate.isPushed {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { presenter.onClosePressed() }
                }
            }
        }
        .footActions {
            if !presenter.isAnswered {
                Button("Decline") { presenter.onDismissSharePressed() }
                    .buttonStyle(.plateQuiet)
                    .disabled(presenter.isWorking)
                Button("Add to Library") { presenter.onAddToLibraryPressed() }
                    .buttonStyle(.platePrimaryWide)
                    .disabled(presenter.isWorking)
            }
        }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    /// One workout: each exercise with its sets.
    private func workout(_ template: WorkoutTemplateModel) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text(verbatim: template.name).plateFont(.title).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: ExerciseTile.columns(dynamicTypeSize), spacing: PlateMetrics.gap) {
                ForEach(template.exercises) { item in
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        ExerciseArtSpace(imageName: Constants.exerciseImageName(for: item.exercise), focus: MuscleFocus(item.exercise))
                            .frame(maxWidth: .infinity)
                            .frame(height: PlateMetrics.actionWide)
                        Text(verbatim: item.exercise.name)
                            .plateFont(.noteStrong)
                            .lineLimit(2, reservesSpace: true)
                            .minimumScaleFactor(0.8)
                        Text(Format.sets(Double(item.setTargets.count))).plateFont(.note).foregroundStyle(.inkSecondary)
                    }
                    .padding(Spacing.m)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .plateSurface()
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

extension CoreBuilder {
    func sharedItemView(router: AnyRouter, delegate: SharedItemDelegate) -> some View {
        SharedItemView(
            presenter: SharedItemPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                delegate: delegate
            )
        )
    }
}

extension CoreRouter {
    func showSharedItemView(delegate: SharedItemDelegate) {
        router.showScreen(delegate.isPushed ? .push : .sheet) { router in
            builder.sharedItemView(router: router, delegate: delegate)
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    RouterView { router in
        builder.sharedItemView(router: router, delegate: SharedItemDelegate(share: ShareModel.mocks[1], senderName: "Charlie"))
    }
}
