//
//  PrebuiltMesocycleDetailView.swift
//  Compound
//
//  Created by Andrew Coyle on 25/09/2026.
//

import SwiftUI

struct PrebuiltMesocycleDetailDelegate {
    let mesocycle: Mesocycle
    /// Reached while making a new plan, which ends once this one is started or changed.
    var isMakingAPlan = false
    /// Once started, the library behind it has done its job too.
    var leavesLibrary = false
    /// Set by onboarding, which resumes once the plan is the active one.
    var onStarted: (@Sendable () -> Void)?
    /// Set when it is picked for a program, which takes the copy.
    var onAdded: (@MainActor (Mesocycle) -> Void)?
}

/// A ready-made block: its workouts, to start as they are. Changing one makes a copy.
struct PrebuiltMesocycleDetailView: View {

    @State var presenter: PrebuiltMesocycleDetailPresenter

    var body: some View {
        PlanPage(title: presenter.mesocycle.name, subtitle: String(localized: "ready-made, by Compound")) {
            Button { presenter.onChangePressed() } label: {
                ProgressNote(
                    symbol: Symbol.duplicate,
                    title: String(localized: "Changing it makes your own copy"),
                    detail: String(localized: "Tap here or on a workout. The original stays in Programs.")
                )
            }
            .buttonStyle(.platePress)
            .accessibilityIdentifier("PrebuiltProgram.change")
            PlateGrid {
                ForEach(presenter.mesocycle.workoutTemplates) { day in plate(day) }
            }
            if let course = presenter.courseText {
                ProgressNote(symbol: Symbol.history, title: course, method: .mesocycleDeload)
            }
        }
        .footCard(foldsBesideTab: true) {
            FootFigure(figure: presenter.setsARound.formatted(), detail: presenter.unitText, foldsToButton: true) {
                Group {
                    if presenter.isAdding {
                        Button("Add This Block", systemImage: Symbol.add) { Task { await presenter.onAddPressed() } }
                    } else {
                        Button("Start It As It Is", systemImage: Symbol.start) { Task { await presenter.onStartPressed() } }
                    }
                }
                .buttonStyle(.platePrimary)
                .disabled(presenter.isStarting)
            }
        }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    private func plate(_ day: WorkoutTemplateModel) -> some View {
        Button { presenter.onChangePressed() } label: {
            if day.exercises.isEmpty {
                VStack(spacing: Spacing.xs) {
                    Image(systemName: Symbol.restDay).plateFont(.title)
                    Text(verbatim: PlanDayNames.rest).plateFont(.plateTitle)
                }
                .foregroundStyle(.inkSecondary)
                .frame(maxWidth: .infinity, minHeight: PlateMetrics.target * 2, maxHeight: .infinity)
                .plateSurface(.missing)
            } else {
                ArtPlate(
                    title: day.name,
                    figure: presenter.sets(day),
                    unit: presenter.unit(day),
                    detail: day.exercises.map(\.exercise.name).formatted(.list(type: .and, width: .narrow)),
                    imageName: day.picture.imageName,
                    focus: day.picture.focus
                )
            }
        }
        .buttonStyle(.platePress)
    }
}

extension CoreBuilder {
    func prebuiltMesocycleDetailView(router: AnyRouter, delegate: PrebuiltMesocycleDetailDelegate) -> some View {
        PrebuiltMesocycleDetailView(
            presenter: PrebuiltMesocycleDetailPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                delegate: delegate
            )
        )
    }
}

extension CoreRouter {
    func showPrebuiltMesocycleDetailView(delegate: PrebuiltMesocycleDetailDelegate) {
        router.showScreen(.push) { router in
            builder.prebuiltMesocycleDetailView(router: router, delegate: delegate)
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    RouterView { router in
        builder.prebuiltMesocycleDetailView(
            router: router,
            delegate: PrebuiltMesocycleDetailDelegate(mesocycle: PrebuiltSeedData.mesocycles.first ?? .mock)
        )
    }
}
