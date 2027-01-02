//
//  ExerciseGapsView.swift
//  Compound
//

import SwiftUI

/// The person's own exercises that don't say what they use or train, filled in together or one by one.
struct ExerciseGapsView: View {

    @State var presenter: ExerciseGapsPresenter

    var body: some View {
        let blanks = presenter.blanks
        let count = blanks.count { $0.source != nil }
        PlanPage(title: String(localized: "Fill In the Blanks"), subtitle: String(localized: "\(blanks.count) exercises")) {
            if blanks.isEmpty {
                ProgressNote(
                    symbol: Symbol.selected,
                    title: String(localized: "Nothing Left to Fill In"),
                    detail: String(localized: "All your exercises say what they use and what they train.")
                )
            } else {
                Text("Tap one to add it yourself. Filling in adds only what is blank, and your sets stay as they are.")
                    .plateFont(.detail)
                    .foregroundStyle(.inkSecondary)
                PlateGrid {
                    ForEach(blanks) { plate($0) }
                }
            }
        }
        .footAction(
            count > 0 ? String(localized: "Fill In \(count) from the Library") : String(localized: "Nothing to Fill In"),
            symbol: Symbol.library,
            isEnabled: count > 0 && !presenter.isSaving
        ) { presenter.onFillPressed() }
        .reducedMotionAnimation(.plate, value: blanks)
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    private func plate(_ blank: ExerciseGapsPresenter.Blank) -> some View {
        Button { presenter.onExercisePressed(blank.exercise) } label: {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(verbatim: blank.exercise.name).plateFont(.plateTitle).lineLimit(3)
                Text(verbatim: blank.exercise.gaps.summary).plateFont(.note).foregroundStyle(.inkSecondary)
                Spacer(minLength: Spacing.s)
                if let source = blank.source {
                    Text("from \(source.name)").plateFont(.detailStrong)
                } else {
                    Text("add it yourself").plateFont(.detail).foregroundStyle(.inkSecondary)
                }
            }
            .multilineTextAlignment(.leading)
            .padding(PlateMetrics.padding)
            .frame(maxWidth: .infinity, minHeight: PlateMetrics.height, maxHeight: .infinity, alignment: .leading)
            .plateSurface()
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("ExerciseGaps.\(blank.exercise.name)")
    }
}

extension CoreBuilder {
    func exerciseGapsView(router: AnyRouter) -> some View {
        ExerciseGapsView(
            presenter: ExerciseGapsPresenter(interactor: interactor, router: CoreRouter(router: router, builder: self))
        )
    }
}

extension CoreRouter {
    func showExerciseGapsView() {
        router.showScreen(.push) { router in
            builder.exerciseGapsView(router: router)
        }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.exerciseGapsView(router: router)
    }
}
