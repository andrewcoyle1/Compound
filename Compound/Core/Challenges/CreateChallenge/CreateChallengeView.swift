//
//  CreateChallengeView.swift
//  Compound
//

import SwiftUI

/// How many workouts, by when, and with whom.
struct CreateChallengeView: View {

    @State var presenter: CreateChallengePresenter

    var body: some View {
        PlanPage(title: String(localized: "A Challenge"), subtitle: String(localized: "for people who like to race")) {
            target
            SegmentPills(options: ChallengeModel.durations, selection: $presenter.durationDays) {
                CreateChallengePresenter.lengthText($0)
            }
            Text("With").plateFont(.plateTitle).accessibilityAddTraits(.isHeader)
            if presenter.candidates.isEmpty {
                ProgressNote(
                    symbol: Symbol.friends,
                    title: String(localized: "No one to invite"),
                    detail: String(localized: "You can invite people you follow who follow you back.")
                )
            } else {
                PersonPicker(users: presenter.candidates, isPicked: presenter.isSelected, onPick: presenter.onCandidatePressed)
                ProgressNote(
                    symbol: Symbol.goal,
                    title: String(localized: "About \(presenter.perWeek) a week each"),
                    detail: presenter.fit
                )
                TextField("A name, if you like", text: $presenter.title)
                    .plateFont(.body)
                    .textInputAutocapitalization(.words)
                    .padding(.horizontal, Spacing.l)
                    .frame(minHeight: PlateMetrics.actionWide)
                    .plateSurface()
                if !presenter.trimmedTitleFits, let message = presenter.validationMessage {
                    Text(verbatim: message).plateFont(.detail).foregroundStyle(.danger)
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close) { presenter.onCancelPressed() }
            }
        }
        .footAction(presenter.startTitle, symbol: Symbol.challenge, isEnabled: presenter.canCreate) { presenter.onCreatePressed() }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
        .interactiveDismissDisabled(presenter.hasUnsavedChanges)
    }

    private var target: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Train").plateFont(.plateTitle).foregroundStyle(.inkSecondary)
            Figure(
                presenter.targetSessions.formatted(),
                unit: String(localized: "times in \(CreateChallengePresenter.lengthText(presenter.durationDays))"),
                font: .figureHuge,
                unitColor: .inkPrimary
            )
            Ruler(String(localized: "Workouts"), value: targetValue, scale: Self.scale, gap: 40) { value in
                String(localized: "\(Int(value)) workouts")
            }
            .padding(.horizontal, -Spacing.l)
        }
    }

    private static let scale = RulerScale(
        range: Double(ChallengeModel.targetRange.lowerBound)...Double(ChallengeModel.targetRange.upperBound),
        step: 1,
        marksPerNumber: 1
    )

    private var targetValue: Binding<Double> {
        Binding { Double(presenter.targetSessions) } set: { presenter.targetSessions = Int($0.rounded()) }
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
