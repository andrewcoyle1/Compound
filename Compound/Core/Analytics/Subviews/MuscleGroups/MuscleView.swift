//
//  MuscleView.swift
//  Compound
//

import SwiftUI

struct MuscleDelegate {
    let muscle: Muscles
}

/// One muscle: its weeks against the 10 to 20 band, and what to try next.
@Observable
@MainActor
class MusclePresenter {
    private let interactor: MuscleGroupsInteractor
    private let router: MuscleGroupsRouter
    private let calendar = Calendar.current

    private(set) var muscle: Muscles
    private(set) var loads: [MuscleLoad] = []
    private(set) var recommendation: VolumeRecommendation.Result?

    init(interactor: MuscleGroupsInteractor, router: MuscleGroupsRouter, delegate: MuscleDelegate) {
        self.interactor = interactor
        self.router = router
        muscle = delegate.muscle
    }

    var load: MuscleLoad? { loads.first { $0.muscle == muscle } }

    /// The least trained first: those are the ones to look at. The one picked is always among them.
    var strip: [MuscleLoad] {
        loads.filter { $0.muscle == muscle || $0.weekly.contains { $0 > 0 } }.reversed()
    }

    /// "6 more", and nil once it is in the band.
    var missingText: String? {
        guard let load, load.isUnderBand else { return nil }
        let missing = MuscleVolume.productiveWeeklySets.lowerBound - load.sets
        return String(localized: "\(missing.formatted(.number.precision(.fractionLength(0...1)))) more")
    }

    /// Where this week falls, or how long it has been short.
    func headline(_ load: MuscleLoad) -> String {
        let weeks = load.weeksUnderBand
        return weeks > 1 ? String(localized: "Under 10 for \(weeks) weeks") : load.tier.label
    }

    func onViewAppear() {
        loadData()
        interactor.trackScreenEvent(event: Event.onAppear(muscle))
    }

    private func loadData() {
        loads = MuscleLoad.all(sessions: interactor.workoutSessions, exercises: interactor.allExercises, calendar: calendar)
        loadRecommendation()
    }

    private func loadRecommendation() {
        let age = interactor.currentUser?.submittedDateOfBirth.flatMap {
            calendar.dateComponents([.year], from: $0, to: Date()).year
        }
        recommendation = VolumeRecommendation.recommend(VolumeRecommendation.inputs(
            muscle: muscle,
            sessions: interactor.workoutSessions.filter(\.isFinishedWorkout),
            templates: Dictionary(interactor.allExercises.map { ($0.id, $0) }) { _, last in last },
            age: age,
            calendar: calendar
        ))
    }

    /// What would fit the plan under way, while the muscle gets fewer than its 10 sets.
    var planFill: PlanGapFill? {
        guard load?.isUnderBand == true, let plan = interactor.activeMesocycle else { return nil }
        return PlanGaps.fill(
            muscle: muscle, days: plan.workoutTemplates, library: interactor.allExercises, sessions: interactor.workoutSessions,
            gym: interactor.favouriteGymProfile
        )
    }

    func onPlanFillPressed() {
        guard let plan = interactor.activeMesocycle else { return }
        router.showEditMesocycleView(delegate: EditMesocycleDelegate(mesocycle: plan))
    }

    func onMusclePicked(_ muscle: Muscles) {
        guard muscle != self.muscle else { return }
        self.muscle = muscle
        loadRecommendation()
        interactor.trackEvent(event: Event.picked(muscle))
    }

    func onEveryDayPressed() {
        router.showMuscleGroupDetailView(muscle: muscle, delegate: MuscleGroupDetailDelegate(), themeColor: Color.Metric.muscleGroups)
    }

    func onAskCoachPressed() {
        router.showCoach(context: CoachContext(kind: .muscleGroup, id: muscle.rawValue, title: muscle.name))
    }

    enum Event: LoggableEvent {
        case onAppear(Muscles)
        case picked(Muscles)

        var eventName: String {
            switch self {
            case .onAppear: return "MuscleView_Appear"
            case .picked: return "MuscleView_Muscle_Picked"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .onAppear(let muscle), .picked(let muscle): return ["muscle": muscle.rawValue]
            }
        }

        var type: LogType { .analytic }
    }
}

struct MuscleView: View {
    @State var presenter: MusclePresenter

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.m) {
                ProgressStrip(items: presenter.strip.map(item), maxChipWidth: nil) { id in
                    if let muscle = Muscles(rawValue: id) { presenter.onMusclePicked(muscle) }
                }
                if let load = presenter.load {
                    ProgressHeadline(
                        figure: load.sets.formatted(.number.precision(.fractionLength(0...1))),
                        unit: String(localized: "sets"),
                        side: presenter.missingText,
                        sideDetail: presenter.missingText == nil ? nil : String(localized: "to reach 10")
                    )
                    BandBars(
                        values: load.weekly,
                        band: MuscleVolume.productiveWeeklySets,
                        bandLabel: String(localized: "10 to 20")
                    ) { $0.formatted(.number.precision(.fractionLength(0...1))) }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Sets each week, the latest last")
                    .accessibilityValue(Text(verbatim: load.weekly.map { Format.sets($0) }.formatted(.list(type: .and, width: .narrow))))
                    // The band is the page's color, so it needs a plate behind it to be seen.
                    .padding(Spacing.l)
                    .plateSurface()
                    // Another muscle's bars rise for themselves.
                    .id(load.muscle)
                    ProgressNote(title: presenter.headline(load), detail: load.tier.explanation, method: .weeklyVolumeTiers)
                }
                ChoiceRow(
                    title: String(localized: "Every Day"),
                    detail: String(localized: "its sets, day by day"),
                    symbol: Symbol.set,
                    isPicked: false
                ) { presenter.onEveryDayPressed() }
                if let recommendation = presenter.recommendation {
                    ProgressNote(
                        symbol: recommendation.action.systemImage,
                        title: recommendation.action.headline,
                        detail: recommendation.action.detail,
                        method: .volumeRecommendation
                    )
                }
                if let fill = presenter.planFill {
                    ChoiceRow(
                        title: fill.exercise.name,
                        detail: String(localized: "would fit in \(fill.dayName). Open your plan to add it."),
                        symbol: Symbol.add,
                        isPicked: false
                    ) { presenter.onPlanFillPressed() }
                }
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
        }
        .scrollIndicators(.hidden)
        .background(Color.canvas)
        .navigationTitle(Text(verbatim: presenter.muscle.name))
        .navigationSubtitle("hard sets in the last 7 days")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            AskCoachToolbarItem { presenter.onAskCoachPressed() }
        }
        .onAppear { presenter.onViewAppear() }
    }

    private func item(_ load: MuscleLoad) -> ProgressStrip.Item {
        ProgressStrip.Item(
            id: load.muscle.rawValue,
            name: load.muscle.name,
            figure: load.sets.formatted(.number.precision(.fractionLength(0...1))),
            isPicked: load.muscle == presenter.muscle
        )
    }
}

extension CoreRouter {
    func showMuscleView(delegate: MuscleDelegate) {
        router.showScreen(.push) { router in
            builder.muscleView(router: router, delegate: delegate)
        }
    }
}

extension CoreBuilder {
    func muscleView(router: AnyRouter, delegate: MuscleDelegate) -> some View {
        MuscleView(
            presenter: MusclePresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                delegate: delegate
            )
        )
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.muscleView(router: router, delegate: MuscleDelegate(muscle: .rearDelts))
    }
}
