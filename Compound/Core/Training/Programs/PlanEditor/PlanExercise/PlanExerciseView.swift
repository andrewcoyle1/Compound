//
//  PlanExerciseView.swift
//  Compound
//

import SwiftUI

/// An exercise of a plan: its sets, reps and how close to failure, with what each change does to the
/// workout and from which round. It changes as it is touched; the plan itself waits for Save.
struct PlanExerciseView: View {
    @State var presenter: PlanExercisePresenter

    var body: some View {
        PlanPage(title: presenter.exercise?.exercise.name ?? "", subtitle: presenter.day?.name ?? "") {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                sets
                if presenter.countsReps {
                    reps
                    repsLeft
                }
                actions
                effect
            }
        }
        .footAction(String(localized: "Done"), symbol: Symbol.selected) { presenter.onDonePressed() }
        .onChange(of: presenter.exercise?.exercise.id) { presenter.onExerciseChanged() }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    private var sets: some View {
        HStack(spacing: Spacing.s) {
            Figure(presenter.sets.formatted(), unit: presenter.sets == 1 ? String(localized: "set") : String(localized: "sets"), font: .hero)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("PlanExercise.sets")
            Button("One set fewer", systemImage: Symbol.decrease) { presenter.onSetsPressed(-1) }
                .disabled(!presenter.canStepSets(-1))
            Button("One set more", systemImage: Symbol.add) { presenter.onSetsPressed(1) }
                .disabled(!presenter.canStepSets(1))
                .accessibilityIdentifier("PlanExercise.moreSets")
        }
        .buttonStyle(PlateRoundStyle(size: PlateMetrics.actionWide, isOnCanvas: true))
    }

    @ViewBuilder
    private var reps: some View {
        if let reps = presenter.reps {
            VStack(alignment: .leading, spacing: Spacing.m) {
                Figure(PlanTargets.text(reps), unit: String(localized: "reps"), font: .figureHuge)
                RangeRuler(
                    title: String(localized: "Reps"),
                    lowTitle: String(localized: "Fewest reps"),
                    highTitle: String(localized: "Most reps"),
                    range: Binding(get: { reps }, set: { presenter.onRepsChanged($0) }),
                    bounds: presenter.repBounds
                )
            }
        } else {
            VStack(alignment: .leading, spacing: Spacing.s) {
                Text("Each set has its own reps").plateFont(.title)
                Button("Make Them All 8 to 12") { presenter.onRepsChanged(SetTarget.defaultRepRange) }.buttonStyle(.plateQuiet)
            }
        }
    }

    private var repsLeft: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text("Stop with this many left").plateFont(.detailStrong).foregroundStyle(.inkSecondary)
            HStack(spacing: Spacing.s) {
                ForEach(0...4, id: \.self) { count in
                    let isPicked = count == 4 ? (presenter.repsLeft ?? 0) >= 4 : presenter.repsLeft == count
                    Button { presenter.onRepsLeftPressed(count) } label: {
                        Text(verbatim: count == 4 ? "4+" : count.formatted())
                    }
                    .buttonStyle(PickStyle(isPicked: isPicked, isWide: true))
                }
            }
            .sensoryFeedback(.selection, trigger: presenter.repsLeft)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Stop with this many left")
    }

    private var actions: some View {
        AdaptiveStack(spacing: Spacing.s) {
            Button("Swap", systemImage: Symbol.swap) { presenter.onSwapPressed() }
            if presenter.hasRounds {
                Button("Round by Round", systemImage: Symbol.library) { presenter.onRoundsPressed() }
                    .accessibilityIdentifier("PlanExercise.rounds")
            }
            Button("Each Set, Rest, Notes", systemImage: Symbol.plateCalculator) { presenter.onMorePressed() }
            Button("Take Out", systemImage: Symbol.delete, role: .destructive) { presenter.onTakeOutPressed() }
        }
        .buttonStyle(PlateCanvasStyle())
    }

    private var effect: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            if presenter.offersScope {
                HStack(spacing: Spacing.s) {
                    ForEach(PlanScope.allCases, id: \.self) { scope in
                        Button(presenter.scopeTitle(scope)) { presenter.onScopePicked(scope) }
                            .buttonStyle(PickStyle(isPicked: presenter.scope == scope, isWide: true, isOnCanvas: false))
                    }
                }
                .sensoryFeedback(.selection, trigger: presenter.scope)
            }
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(verbatim: presenter.effectTitle).plateFont(.plateTitle)
                    Text(verbatim: presenter.effectDetail).plateFont(.detail).foregroundStyle(.inkSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                MethodInfoButton(.workoutLength, color: .inkSecondary)
            }
        }
        .padding(PlateMetrics.padding)
        .plateSurface()
    }
}

extension CoreBuilder {
    func planExerciseView(router: AnyRouter, delegate: PlanExerciseDelegate) -> some View {
        PlanExerciseView(presenter: PlanExercisePresenter(
            interactor: interactor,
            router: CoreRouter(router: router, builder: self),
            delegate: delegate
        ))
    }
}

extension CoreRouter {
    func showPlanExerciseView(delegate: PlanExerciseDelegate) {
        router.showScreen(.push) { router in
            builder.planExerciseView(router: router, delegate: delegate)
        }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    let editor = PlanEditor(interactor: builder.interactor, plan: .mock, isNew: false)
    let day = editor.plan.workoutTemplates[0]
    RouterView { router in
        builder.planExerciseView(router: router, delegate: PlanExerciseDelegate(editor: editor, dayId: day.id, slotId: day.exercises[0].id))
    }
}
