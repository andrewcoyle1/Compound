//
//  PlanGapsView.swift
//  Compound
//

import SwiftUI

/// The gaps the user has said they mean, by plan. Kept on this iPhone.
@MainActor
struct MeantGaps {
    static let key = "plan_gaps_meant"
    let defaults: UserDefaults

    func areas(planId: String) -> [String] {
        (defaults.dictionary(forKey: Self.key)?[planId] as? [String]) ?? []
    }

    func mean(_ areas: [PlanGap.Area], planId: String) {
        var all = defaults.dictionary(forKey: Self.key) ?? [:]
        all[planId] = areas.map(\.rawValue)
        defaults.set(all, forKey: Self.key)
    }

    /// Areas with no exercise of their own that nobody has said they mean. A plan of a single workout, or
    /// one barely begun, is not finished enough to say what it lacks.
    func leftOut(of plan: Mesocycle) -> [PlanGap.Area] {
        let training = plan.workoutTemplates.filter { !$0.exercises.isEmpty }
        guard training.count > 1, training.reduce(0, { $0 + $1.exercises.count }) > 4 else { return [] }
        let meant = areas(planId: plan.id)
        return PlanGaps.areas(training).filter { $0.sets == 0 && !meant.contains($0.area.rawValue) }.map(\.area)
    }
}

@Observable
@MainActor
final class PlanGapsPresenter {

    private let interactor: PlanEditorInteractor
    private let router: PlanEditorRouter
    private let editor: PlanEditor
    private let meant: MeantGaps

    private(set) var picked: PlanGap.Area?

    init(interactor: PlanEditorInteractor, router: PlanEditorRouter, delegate: PlanEditorDelegate, defaults: UserDefaults = .standard) {
        self.interactor = interactor
        self.router = router
        editor = delegate.editor
        meant = MeantGaps(defaults: defaults)
        picked = meant.leftOut(of: editor.plan).first
    }

    func onViewAppear() { interactor.trackScreenEvent(event: Event.onAppear) }

    var planName: String { editor.displayName }
    var gaps: [PlanGap] { PlanGaps.areas(editor.plan.workoutTemplates.map(editor.next)) }
    var leftOut: [PlanGap.Area] { gaps.filter { $0.sets == 0 }.map(\.area) }

    var title: String {
        leftOut.isEmpty ? String(localized: "Nothing is left out") : String(localized: "\(leftOut.count) muscles are left out")
    }

    var fill: PlanGapFill? {
        picked.flatMap {
            PlanGaps.fill(
                $0, days: editor.plan.workoutTemplates, library: interactor.allExercises, sessions: interactor.workoutSessions,
                gym: interactor.favouriteGymProfile
            )
        }
    }

    var mainTitle: String {
        guard let fill else { return String(localized: "Done") }
        return String(localized: "Add It to \(fill.dayName)")
    }

    func onPicked(_ area: PlanGap.Area) {
        picked = area
        interactor.playHaptic(option: .selection)
    }

    func onMainPressed() {
        guard let fill else { return router.dismissScreen() }
        editor.edit(day: fill.dayId) { day in
            let slot = WorkoutTemplateExercise(exercise: fill.exercise, setTargets: PlanTargets.withSets(3, [SetTarget.standard(setNumber: 1)]), setRestTimers: false)
            day.exercises.append(slot)
        }
        interactor.trackEvent(event: Event.filled)
        interactor.playHaptic(option: .success)
        picked = leftOut.first
        if picked == nil { router.dismissScreen() }
    }

    func onMeantPressed() {
        meant.mean(leftOut, planId: editor.plan.id)
        interactor.playHaptic(option: .success)
        router.dismissScreen()
    }
}

extension PlanGapsPresenter {
    enum Event: LoggableEvent {
        case onAppear
        case filled

        var eventName: String {
            switch self {
            case .onAppear: return "PlanGapsView_Appear"
            case .filled: return "PlanGapsView_Filled"
            }
        }

        var parameters: [String: Any]? { nil }
        var type: LogType { .analytic }
    }
}

/// The sets a round each muscle gets from exercises of its own, and what would fill a gap.
struct PlanGapsView: View {
    @State var presenter: PlanGapsPresenter

    var body: some View {
        PlanPage(title: presenter.planName, subtitle: String(localized: "sets in a round")) {
            PlateGrid(columns: 3) {
                ForEach(presenter.gaps) { gap in
                    if gap.sets == 0 {
                        let isPicked = gap.area == presenter.picked
                        Button { presenter.onPicked(gap.area) } label: { plate(gap, surface: isPicked ? .picked : .missing) }
                            .buttonStyle(.platePress)
                            .accessibilityAddTraits(isPicked ? .isSelected : [])
                    } else {
                        plate(gap, surface: .surface)
                    }
                }
            }
            ProgressNote(
                symbol: Symbol.muscleGroup,
                title: presenter.title,
                detail: String(localized: "That’s fine if you mean it. Sets you do as part of another lift aren’t counted here."),
                method: .plannedSetsPerMuscle
            )
            if let fill = presenter.fill {
                Text("What Would Fill It").plateFont(.plateTitle).accessibilityAddTraits(.isHeader)
                ArtPlate(
                    title: fill.exercise.name,
                    figure: String(localized: "\(3) sets"),
                    detail: String(localized: "in \(fill.dayName)"),
                    imageName: Constants.exerciseImageName(for: fill.exercise),
                    focus: MuscleFocus(fill.exercise)
                )
            }
            if !presenter.leftOut.isEmpty {
                Button("I Mean It", systemImage: Symbol.selected) { presenter.onMeantPressed() }.buttonStyle(PlateCanvasStyle())
            }
        }
        .footAction(presenter.mainTitle, symbol: presenter.fill == nil ? Symbol.selected : Symbol.add) { presenter.onMainPressed() }
        .reducedMotionAnimation(.plate, value: presenter.gaps)
        .onAppear { presenter.onViewAppear() }
    }

    private func plate(_ gap: PlanGap, surface: PlateSurface) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: gap.area.name).plateFont(.detailStrong).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: Spacing.s)
            Text(verbatim: gap.sets.formatted()).plateFont(.figureLarge)
            Text(verbatim: gap.dayName ?? String(localized: "add some")).plateFont(.note).foregroundStyle(surface.softInk).lineLimit(1)
        }
        .padding(PlateMetrics.gap)
        .frame(maxWidth: .infinity, minHeight: PlateMetrics.height * 0.75, alignment: .leading)
        .plateSurface(surface)
        .accessibilityElement(children: .combine)
    }
}

extension CoreBuilder {
    func planGapsView(router: AnyRouter, delegate: PlanEditorDelegate) -> some View {
        PlanGapsView(presenter: PlanGapsPresenter(interactor: interactor, router: CoreRouter(router: router, builder: self), delegate: delegate))
    }
}

extension CoreRouter {
    func showPlanGapsView(delegate: PlanEditorDelegate) {
        router.showScreen(.push) { router in
            builder.planGapsView(router: router, delegate: delegate)
        }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    let editor = PlanEditor(interactor: builder.interactor, plan: .mock, isNew: false)
    return RouterView { router in
        builder.planGapsView(router: router, delegate: PlanEditorDelegate(editor: editor))
    }
}
