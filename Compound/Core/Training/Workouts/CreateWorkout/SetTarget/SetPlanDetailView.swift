import SwiftUI

struct SetPlanDetailDelegate {
    /// The set as the editor holds it when the sheet opens. The sheet is its only editor while it
    /// is open, so it keeps its own copy and hands each change back rather than reading a binding.
    let setTarget: SetTarget
    let onChange: @MainActor (SetTarget) -> Void
}

struct SetPlanDetailView: View {

    @State var presenter: SetPlanDetailPresenter

    var body: some View {
        SheetFrame {
            SheetTitle(
                title: presenter.title,
                detail: String(localized: "Drops and mini-sets count with their set. Progression plans from the first piece.")
            )
            PlateRows {
                MenuRow(name: String(localized: "Set Type"), options: presenter.kinds, selection: $presenter.setType) { presenter.kindTitle($0) }
                if presenter.showsDrops {
                    count(presenter.dropCountTitle, $presenter.dropCount, in: presenter.dropCountRange)
                    NumberRow(name: String(localized: "Reps on Each Drop"), value: $presenter.dropReps, prompt: String(localized: "To failure"))
                }
                if presenter.showsMiniSets {
                    count(presenter.miniSetCountTitle, $presenter.miniSetCount, in: presenter.miniSetCountRange)
                }
                if presenter.showsAMRAPTarget {
                    NumberRow(name: String(localized: "Target Reps"), value: $presenter.amrapTargetReps, prompt: String(localized: "Optional"))
                }
                if presenter.showsPartialReps {
                    MenuRow(
                        name: String(localized: "Partial Reps"),
                        options: presenter.partialRepsChoices,
                        selection: $presenter.partialReps
                    ) { presenter.partialRepsTitle($0) }
                }
                if presenter.showsHoldSeconds {
                    MenuRow(
                        name: String(localized: "Duration"),
                        options: presenter.holdSecondsChoices,
                        selection: $presenter.holdSeconds
                    ) { presenter.holdSecondsTitle($0) }
                }
            }
            if presenter.showsDrops {
                Text("Each Drop").plateFont(.plateTitle).accessibilityAddTraits(.isHeader)
                AdaptiveStack(spacing: Spacing.s) {
                    ForEach(presenter.dropSteps, id: \.self) { percent in
                        let isPicked = presenter.dropStep == percent
                        Button(presenter.dropStepTitle(percent)) { presenter.onDropStepPressed(percent) }
                            .buttonStyle(PickStyle(isPicked: isPicked, isWide: true, isOnCanvas: true))
                            .accessibilityAddTraits(isPicked ? .isSelected : [])
                    }
                }
            }
        }
        .footAction(String(localized: "Done"), symbol: Symbol.selected) { presenter.onDonePressed() }
        .onAppear {
            presenter.onViewAppear()
        }
    }

    private func count(_ title: String, _ value: Binding<Int>, in range: ClosedRange<Int>) -> some View {
        StepRow(title: title, canDecrease: value.wrappedValue > range.lowerBound, canIncrease: value.wrappedValue < range.upperBound) {
            value.wrappedValue += $0
        }
    }
}

extension CoreBuilder {

    func setPlanDetailView(router: AnyRouter, delegate: SetPlanDetailDelegate) -> some View {
        SetPlanDetailView(
            presenter: SetPlanDetailPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                delegate: delegate
            )
        )
    }

}

extension CoreRouter {

    func showSetPlanDetailView(delegate: SetPlanDetailDelegate) {
        router.showScreen(.sheetConfig(config: .half)) { router in
            builder.setPlanDetailView(router: router, delegate: delegate)
        }
    }

}

#Preview("Drop set") {
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    let delegate = SetPlanDetailDelegate(
        setTarget: SetTarget(setNumber: 3, minReps: 8, maxReps: 8, setType: .drop, dropCount: 2),
        onChange: { _ in }
    )

    return RouterView { router in
        builder.setPlanDetailView(router: router, delegate: delegate)
    }
}
