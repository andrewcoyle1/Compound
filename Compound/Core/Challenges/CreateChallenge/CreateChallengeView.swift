//
//  CreateChallengeView.swift
//  Compound
//

import SwiftUI

/// Together or a race, how many workouts, by when, and whom to ask.
struct CreateChallengeView: View {

    @State var presenter: CreateChallengePresenter

    var body: some View {
        PlanPage(title: "", subtitle: "") {
            StageTitle(title: String(localized: "New challenge"))
            ChoiceRow(
                title: String(localized: "Together"), detail: String(localized: "one target, and every workout helps"),
                symbol: Symbol.friends, isPicked: presenter.isTogether
            ) { presenter.isTogether = true }
            ChoiceRow(
                title: String(localized: "A race"), detail: String(localized: "everyone to the same number, first one wins"),
                symbol: Symbol.challenge, isPicked: !presenter.isTogether
            ) { presenter.isTogether = false }
            TargetStepper(
                value: presenter.targetSessions, unit: presenter.targetUnit, range: ChallengeModel.targetRange,
                onLess: presenter.onLessPressed, onMore: presenter.onMorePressed
            )
            SegmentPills(options: ChallengeModel.durations, selection: $presenter.durationDays) { TakeBreakPresenter.lengthText($0) }
            Text("Ask").plateFont(.plateTitle).accessibilityAddTraits(.isHeader)
            if presenter.candidates.isEmpty {
                ProgressNote(
                    symbol: Symbol.friends,
                    title: String(localized: "No one to invite"),
                    detail: String(localized: "You can invite people you follow who follow you back.")
                )
            } else {
                PersonPicker(users: presenter.candidates, isPicked: presenter.isSelected, onPick: presenter.onCandidatePressed)
                let note = presenter.note
                ProgressNote(symbol: Symbol.goal, title: note.title, detail: note.detail)
            }
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close) { presenter.onCancelPressed() }
            }
        }
        .footAction(presenter.askTitle, symbol: Symbol.sendPlan, isEnabled: presenter.canCreate) { presenter.onCreatePressed() }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
        .interactiveDismissDisabled(presenter.hasUnsavedChanges)
    }
}

/// A large number with one less and one more beside it. Holding a button keeps it going.
struct TargetStepper: View {
    let value: Int
    let unit: String
    let range: ClosedRange<Int>
    let onLess: () -> Void
    let onMore: () -> Void

    var body: some View {
        HStack(spacing: Spacing.m) {
            step(Symbol.decrease, isEnabled: value > range.lowerBound, action: onLess)
            VStack(spacing: 0) {
                Text(verbatim: value.formatted())
                    .plateFont(.figureHuge)
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(verbatim: unit).plateFont(.detailStrong).foregroundStyle(.inkSecondary).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .reducedMotionAnimation(.plate, value: value)
            step(Symbol.add, isEnabled: value < range.upperBound, action: onMore)
        }
        .padding(.vertical, Spacing.s)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(unit)
        .accessibilityValue(value.formatted())
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onMore()
            case .decrement: onLess()
            @unknown default: break
            }
        }
        .sensoryFeedback(.selection, trigger: value)
    }

    private func step(_ symbol: String, isEnabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol) }
            .buttonStyle(PlateRoundStyle(isOnCanvas: true))
            .buttonRepeatBehavior(.enabled)
            .disabled(!isEnabled)
    }
}

extension CoreBuilder {
    func createChallengeView(router: AnyRouter) -> some View {
        CreateChallengeView(
            presenter: CreateChallengePresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            )
        )
    }
}

extension CoreRouter {
    func showCreateChallengeView() {
        router.showScreen(.sheet) { router in
            builder.createChallengeView(router: router)
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    RouterView { router in
        builder.createChallengeView(router: router)
    }
}
