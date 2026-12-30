//
//  PlanRoundsView.swift
//  Compound
//

import SwiftUI

/// One exercise's sets in every round of a plan, each round a stack of them. Tap a round, then add or
/// take a set, for that round or from there on.
struct PlanRoundsView: View {
    @State var presenter: PlanRoundsPresenter

    private var editor: PlanEditor { presenter.editor }

    var body: some View {
        PlanPage(title: presenter.exercise?.exercise.name ?? "", subtitle: String(localized: "sets in each round")) {
            VStack(alignment: .leading, spacing: Spacing.l) {
                sets
                stacks
                if presenter.offersScope { scope }
                if editor.isEasy(presenter.picked) { easy }
                notes
                if presenter.canShape { shapes }
            }
        }
        .footAction(String(localized: "Done"), symbol: Symbol.selected) { presenter.onDonePressed() }
        .onAppear { presenter.onViewAppear() }
    }

    private var sets: some View {
        HStack(spacing: Spacing.s) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Figure(presenter.sets(presenter.picked).formatted(), unit: presenter.sets(presenter.picked) == 1 ? String(localized: "set") : String(localized: "sets"), font: .hero)
                    .accessibilityIdentifier("PlanRounds.sets")
                Text(verbatim: presenter.reach).plateFont(.detailStrong).foregroundStyle(.inkSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if presenter.canEdit {
                Button("One set fewer", systemImage: Symbol.decrease) { presenter.onStepPressed(-1) }
                    .disabled(!presenter.canStep(-1))
                Button("One set more", systemImage: Symbol.add) { presenter.onStepPressed(1) }
                    .disabled(!presenter.canStep(1))
                    .accessibilityIdentifier("PlanRounds.more")
            }
        }
        .buttonStyle(PlateRoundStyle(size: PlateMetrics.actionWide, isOnCanvas: true))
    }

    private var stacks: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .bottom, spacing: Spacing.s) {
                ForEach(1...editor.rounds, id: \.self) { round in
                    RoundStack(
                        round: round,
                        sets: presenter.sets(round),
                        most: presenter.most,
                        isPicked: round == presenter.picked,
                        isDone: presenter.isDone(round),
                        isEasy: editor.isEasy(round)
                    ) { presenter.onRoundPicked(round) }
                    // Seven fit across; the rest scroll.
                    .containerRelativeFrame(.horizontal, count: min(max(editor.rounds, 4), 7), spacing: Spacing.s)
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
    }

    private var scope: some View {
        HStack(spacing: Spacing.s) {
            ForEach([PlanScope.onlyThisRound, .fromNowOn], id: \.self) { scope in
                Button(presenter.scopeTitle(scope)) { presenter.onScopePicked(scope) }
                    .buttonStyle(PickStyle(isPicked: presenter.scope == scope, isWide: true))
            }
        }
        .sensoryFeedback(.selection, trigger: presenter.scope)
    }

    private var easy: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            ProgressNote(
                symbol: Symbol.restDay,
                title: String(localized: "It rests you"),
                detail: String(localized: "About half the sets, at a lighter weight."),
                method: .mesocycleDeload
            )
            Button("No Easy Round in This Plan") { presenter.onNoEasyRoundPressed() }.buttonStyle(PlateCanvasStyle())
        }
    }

    @ViewBuilder
    private var notes: some View {
        VStack(spacing: Spacing.s) {
            if presenter.isDone(presenter.picked) {
                ProgressNote(
                    symbol: Symbol.history,
                    title: String(localized: "What’s done is done"),
                    detail: String(localized: "A change starts with your next workout.")
                )
            }
            if let muscle = presenter.muscleTitle {
                ProgressNote(
                    symbol: Symbol.muscleGroup,
                    title: muscle,
                    detail: presenter.muscleDetail,
                    method: presenter.isAWeek ? .weeklyVolumeTiers : .plannedSetsPerMuscle
                )
            }
            ProgressNote(symbol: Symbol.rest, title: presenter.workoutText, method: .workoutLength)
        }
    }

    private var shapes: some View {
        AdaptiveStack(spacing: Spacing.s) {
            Button("The Same Every Round") { presenter.onSamePressed() }.disabled(presenter.isSameEveryRound)
            Button("Add as I Go") { presenter.onAddAsYouGoPressed() }
        }
        .buttonStyle(PlateCanvasStyle())
    }
}

/// A round as its sets, one on another.
private struct RoundStack: View {
    let round: Int
    let sets: Int
    /// The tallest beside it.
    let most: Int
    let isPicked: Bool
    let isDone: Bool
    let isEasy: Bool
    let action: () -> Void

    private enum Metrics {
        static let gap: CGFloat = 3
        static let tallest: CGFloat = 28
        static let radius: CGFloat = 6
    }

    private var height: CGFloat {
        let room = PlateMetrics.chartHeight - Metrics.gap * CGFloat(max(most - 1, 0))
        return min(Metrics.tallest, room / CGFloat(max(most, 1)))
    }

    private var fill: Color { isPicked ? .accentColor : isEasy ? .inkTertiary : .doneMark }

    var body: some View {
        Button(action: action) {
            VStack(spacing: Metrics.gap) {
                ForEach(0..<sets, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: Metrics.radius, style: .continuous).fill(fill).frame(height: height)
                }
                HStack(spacing: Spacing.xxs) {
                    if isDone { Image(systemName: Symbol.selected) }
                    Text(round, format: .number)
                }
                .plateFont(isPicked ? .figureMini : .noteStrong)
                .foregroundStyle(isPicked ? .inkPrimary : .inkSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(minHeight: PlateMetrics.target / 2)
            }
            .frame(maxWidth: .infinity, minHeight: PlateMetrics.target, alignment: .bottom)
            .contentShape(.rect)
        }
        .buttonStyle(.platePress)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .reducedMotionAnimation(.plate, value: sets)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Round \(round), \(Format.sets(Double(sets)))"))
        .accessibilityValue(isDone ? Text("Done") : isEasy ? Text("Easy") : Text(verbatim: ""))
        .accessibilityAddTraits(isPicked ? [.isButton, .isSelected] : .isButton)
    }
}

extension CoreBuilder {
    func planRoundsView(router: AnyRouter, delegate: PlanExerciseDelegate) -> some View {
        PlanRoundsView(presenter: PlanRoundsPresenter(
            interactor: interactor,
            router: CoreRouter(router: router, builder: self),
            delegate: delegate
        ))
    }
}

extension CoreRouter {
    func showPlanRoundsView(delegate: PlanExerciseDelegate) {
        router.showScreen(.push) { router in
            builder.planRoundsView(router: router, delegate: delegate)
        }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    let editor = PlanEditor(interactor: builder.interactor, plan: .mock, isNew: false)
    let day = editor.plan.workoutTemplates[0]
    RouterView { router in
        builder.planRoundsView(router: router, delegate: PlanExerciseDelegate(editor: editor, dayId: day.id, slotId: day.exercises[0].id))
    }
}
