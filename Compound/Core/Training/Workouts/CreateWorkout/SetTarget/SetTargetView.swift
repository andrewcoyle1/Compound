import Foundation
import SwiftUI

/// What the set-target editor offers beside the targets.
enum SetTargetScope: Equatable {
    /// A logged session's targets, from the tracker, which keeps only the targets.
    case session
    /// A template exercise: its targets and its plan (warm-ups, rest, notes, link, substitutions,
    /// weekly variation).
    case template
    /// One week's variation of a template exercise: its targets only.
    case week(Int)
}

struct SetTargetDelegate {
    var exercise: Binding<WorkoutTemplateExercise>
    var scope: SetTargetScope = .session
}

struct SetTargetView: View {

    @State var presenter: SetTargetPresenter

    var body: some View {
        PlanPage(title: presenter.title, subtitle: presenter.workingExercise.exercise.name) {
            PlateRows {
                ForEach($presenter.workingExercise.setTargets) { SetTargetRow(presenter: presenter, setTarget: $0) }
            }
            AddPlate(title: String(localized: "Add Set")) { presenter.onAddSetPressed() }
                .accessibilityLabel("Add set target")
            if presenter.showsPlan {
                ExercisePlanSection(presenter: presenter)
            }
            if presenter.showsRestTimers {
                SwitchPlate(
                    title: String(localized: "Set Rest Timers"),
                    detail: String(localized: "This will override default exercise settings."),
                    isOn: $presenter.workingExercise.setRestTimers
                )
            }
        }
        .reducedMotionAnimation(.plate, value: presenter.workingExercise.setTargets.map(\.id))
        .scrollDismissesKeyboard(.interactively)
        .footActions {
            Button("Save") { presenter.onSavePressed() }
                .buttonStyle(.platePrimaryWide)
                .accessibilityIdentifier("SetTarget.save")
        }
        .onAppear {
            presenter.onViewAppear()
        }
        .onDisappear {
            presenter.onViewDisappear()
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close) {
                    presenter.onClosePressed()
                }
            }
        }
        .interactiveDismissDisabled(presenter.hasUnsavedChanges)
    }
}

/// One set: the reps from and to, and the reps to leave. With the set plan on, its kind under them.
private struct SetTargetRow: View {
    let presenter: SetTargetPresenter
    @Binding var setTarget: SetTarget

    private var number: Int { setTarget.setNumber }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack {
                Text("Set \(number)").plateFont(.plateTitle)
                Spacer(minLength: 0)
                Button("Delete set \(number)", systemImage: Symbol.delete) { presenter.onDeleteSetPressed(setTarget) }
                    .labelStyle(.iconOnly)
                    .buttonStyle(PlateRoundStyle(size: PlateMetrics.target))
            }
            AdaptiveStack(spacing: Spacing.s) {
                reps("Reps Min", $setTarget.minReps).accessibilityLabel("Set \(number), minimum reps")
                reps("Reps Max", $setTarget.maxReps).accessibilityLabel("Set \(number), maximum reps")
                left
            }
            if presenter.plansSets { plan }
        }
        .padding(.vertical, Spacing.m)
    }

    private func reps(_ title: LocalizedStringKey, _ value: Binding<Int?>) -> some View {
        field(title) {
            TextField(title, text: repsText(value), prompt: Text(verbatim: Format.placeholder))
                .keyboardType(.numberPad)
                .plateFont(.figureSmall)
        }
    }

    /// The reps in reserve the set aims for, 0 to 6+, or none. It is the RIR a logged set starts
    /// with in the tracker, and an AMRAP or failure set without one aims for none in reserve.
    private var left: some View {
        let text = setTarget.rirTarget.map(EffortScale.rirText)
        return Menu {
            Picker("Reps in reserve", selection: $setTarget.rirTarget) {
                Text("None").tag(Int?.none)
                ForEach(EffortScale.rirChoices, id: \.self) { rir in
                    Text(verbatim: EffortScale.rirText(rir)).tag(Int?.some(rir))
                }
            }
        } label: {
            field("RIR") { Text(verbatim: text ?? Format.placeholder).plateFont(.figureSmall) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Set \(number), reps in reserve")
        .accessibilityValue(text ?? String(localized: "None"))
    }

    private func field(_ title: LocalizedStringKey, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).plateFont(.note).foregroundStyle(.inkSecondary).lineLimit(1).accessibilityHidden(true)
            content()
        }
        .padding(.horizontal, Spacing.m)
        .padding(.vertical, Spacing.s)
        .frame(maxWidth: .infinity, minHeight: PlateMetrics.actionWide, alignment: .leading)
        .background(.quietFill, in: .rect(cornerRadius: Radius.m, style: .continuous))
        .contentShape(.rect)
    }

    /// The set's kind and its plan, which open that set's plan.
    private var plan: some View {
        let summary = presenter.planSummary(for: setTarget)
        return Button { presenter.onSetPlanPressed(setTarget) } label: {
            HStack(spacing: Spacing.s) {
                Text(verbatim: presenter.planChip(for: setTarget) ?? presenter.planTitle(for: setTarget)).plateFont(.detailStrong)
                if let summary { Text(verbatim: summary).plateFont(.detail).foregroundStyle(.inkSecondary) }
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward").plateFont(.noteStrong).foregroundStyle(.inkTertiary)
            }
            .multilineTextAlignment(.leading)
            .frame(minHeight: PlateMetrics.target)
            .contentShape(.rect)
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(presenter.planAccessibilityLabel(for: setTarget))
        .accessibilityValue(summary ?? "")
        .accessibilityAddTraits(.isButton)
    }

    /// A rep count is at least one: a target of 0 reps would be prescribed and then progressed.
    private func repsText(_ value: Binding<Int?>) -> Binding<String> {
        Binding(
            get: { value.wrappedValue.map(String.init) ?? "" },
            set: { newValue in
                let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
                value.wrappedValue = Int(trimmed).map { max($0, 1) }
            }
        )
    }
}

extension CoreBuilder {

    func setTargetView(router: AnyRouter, delegate: SetTargetDelegate) -> some View {
        SetTargetView(
            presenter: SetTargetPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                delegate: delegate
            )
        )
    }

}

extension CoreRouter {

    func showSetTargetView(delegate: SetTargetDelegate) {
        router.showScreen(.sheet) { router in
            builder.setTargetView(router: router, delegate: delegate)
        }
    }

}

#Preview {
    @Previewable @State var exercise: WorkoutTemplateExercise = WorkoutTemplateExercise(exercise: .mock, setRestTimers: false)
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    let delegate = SetTargetDelegate(exercise: $exercise, scope: .template)

    return RouterView { router in
        builder.setTargetView(router: router, delegate: delegate)
    }

}
