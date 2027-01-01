//
//  PlanTimeView.swift
//  Compound
//

import SwiftUI

@Observable
@MainActor
final class PlanTimePresenter {

    private let interactor: PlanEditorInteractor
    private let router: PlanEditorRouter
    private let editor: PlanEditor
    let dayId: String

    let usual: Int
    let ways: [PlanTimeSaver]
    private(set) var picked: PlanTimeSaver?

    init(interactor: PlanEditorInteractor, router: PlanEditorRouter, delegate: PlanWorkoutDelegate) {
        self.interactor = interactor
        self.router = router
        let editor = delegate.editor
        self.editor = editor
        dayId = delegate.dayId
        usual = PlanTime.usualMinutes(interactor.workoutSessions) ?? 0
        ways = PlanTime.ways(for: delegate.dayId, in: editor.plan, seconds: editor.seconds)
        picked = ways.first
    }

    func onViewAppear() { interactor.trackScreenEvent(event: Event.onAppear) }

    var day: WorkoutTemplateModel? { editor.day(dayId) }

    var minutes: Int { day.map { TodaysWorkoutCardPresenter.aboutMinutes(editor.seconds($0)) } ?? 0 }
    var over: Int { max(minutes - usual, 0) }

    /// "56 min after this"
    private var after: WorkoutTemplateModel? {
        picked.flatMap { way in PlanTime.applying(way.way, to: editor.plan, dayId: dayId).workoutTemplates.first { $0.id == dayId } }
    }

    var setsAfter: Int { (after ?? day).map(editor.sets) ?? 0 }
    var minutesAfter: String {
        let minutes = (after ?? day).map { TodaysWorkoutCardPresenter.aboutMinutes(editor.seconds($0)) } ?? 0
        return String(localized: "sets, ~\(minutes) min after this")
    }

    func exercises(of saver: PlanTimeSaver) -> [WorkoutTemplateExercise] {
        let ids: [String]
        switch saver.way {
        case .pair(let one, let other): ids = [one, other]
        case .takeOut(let id): ids = [id]
        case .shorterRests, .move: ids = []
        }
        return day?.exercises.filter { ids.contains($0.id) } ?? []
    }

    func title(_ saver: PlanTimeSaver) -> String {
        switch saver.way {
        case .pair, .takeOut: return exercises(of: saver).map(\.exercise.name).formatted(.list(type: .and))
        case .shorterRests: return String(localized: "Shorter Rests")
        case .move(let ids, let target): return String(localized: "Move \(ids.count) to \(editor.day(target)?.name ?? "")")
        }
    }

    func detail(_ saver: PlanTimeSaver) -> String {
        switch saver.way {
        case .pair: return String(localized: "as a superset")
        case .takeOut: return String(localized: "take it out")
        case .shorterRests: return String(localized: "30 seconds less, never under a minute")
        case .move: return String(localized: "the last of them")
        }
    }

    func symbol(_ saver: PlanTimeSaver) -> String {
        switch saver.way {
        case .pair: return Symbol.superset
        case .takeOut: return Symbol.delete
        case .shorterRests: return Symbol.rest
        case .move: return Symbol.moveLater
        }
    }

    var mainTitle: String {
        switch picked?.way {
        case .pair: return String(localized: "Make It a Superset")
        case .takeOut: return String(localized: "Take It Out")
        case .shorterRests: return String(localized: "Shorten the Rests")
        case .move, nil: return String(localized: "Move Them")
        }
    }

    func onPicked(_ saver: PlanTimeSaver) {
        picked = saver
        interactor.playHaptic(option: .selection)
    }

    func onMainPressed() {
        guard let picked else { return }
        editor.edit { $0 = PlanTime.applying(picked.way, to: $0, dayId: dayId) }
        interactor.trackEvent(event: Event.shortened(minutes: picked.minutes))
        interactor.playHaptic(option: .success)
        router.dismissScreen()
    }
}

extension PlanTimePresenter {
    enum Event: LoggableEvent {
        case onAppear
        case shortened(minutes: Int)

        var eventName: String {
            switch self {
            case .onAppear: return "PlanTimeView_Appear"
            case .shortened: return "PlanTimeView_Shortened"
            }
        }

        var parameters: [String: Any]? {
            if case .shortened(let minutes) = self { return ["minutes": minutes] }
            return nil
        }

        var type: LogType { .analytic }
    }
}

/// A workout that runs over what the user usually has, and ways to get the time back.
struct PlanTimeView: View {
    @State var presenter: PlanTimePresenter

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        PlanPage(title: presenter.day?.name ?? "", subtitle: String(localized: "longer than you usually train")) {
            AdaptiveStack(verticalAlignment: .bottom) {
                Figure(presenter.minutes.formatted(), unit: String(localized: "min"), font: .hero)
                Spacer(minLength: Spacing.s)
                HStack(alignment: .bottom) {
                    VStack(alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing, spacing: 0) {
                        Text("\(presenter.over) over").plateFont(.title)
                        Text("your usual \(presenter.usual)").plateFont(.detail).foregroundStyle(.inkSecondary)
                    }
                    MethodInfoButton(.workoutLength, color: .inkSecondary)
                }
            }
            Text("Ways to Get It Back").plateFont(.plateTitle).accessibilityAddTraits(.isHeader)
            PlateGrid {
                ForEach(presenter.ways) { way in
                    let isPicked = way == presenter.picked
                    Button { presenter.onPicked(way) } label: { plate(way, surface: isPicked ? .picked : .surface) }
                        .buttonStyle(.platePress)
                        .accessibilityAddTraits(isPicked ? .isSelected : [])
                }
            }
        }
        .footCard(phase: presenter.picked, foldsBesideTab: true) {
            VStack(spacing: Spacing.m) {
                Figure(presenter.setsAfter.formatted(), unit: presenter.minutesAfter, font: .footFigure)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .leftOutWhenFolded()
                Button(presenter.mainTitle, systemImage: presenter.picked.map(presenter.symbol) ?? Symbol.selected) { presenter.onMainPressed() }
                    .buttonStyle(.platePrimaryWide)
                    .disabled(presenter.picked == nil)
            }
        }
        .onAppear { presenter.onViewAppear() }
    }

    private func plate(_ way: PlanTimeSaver, surface: PlateSurface) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Image(systemName: presenter.symbol(way)).plateFont(.title).accessibilityHidden(true)
            Spacer(minLength: Spacing.s)
            Text("−\(way.minutes) min").plateFont(.figureSmall)
            Text(verbatim: presenter.title(way)).plateFont(.plateTitle).lineLimit(3)
            Text(verbatim: presenter.detail(way)).plateFont(.detail).foregroundStyle(surface.softInk)
        }
        .multilineTextAlignment(.leading)
        .padding(PlateMetrics.padding)
        .frame(maxWidth: .infinity, minHeight: PlateMetrics.height, maxHeight: .infinity, alignment: .leading)
        .plateSurface(surface)
        .accessibilityElement(children: .combine)
    }
}

extension CoreBuilder {
    func planTimeView(router: AnyRouter, delegate: PlanWorkoutDelegate) -> some View {
        PlanTimeView(presenter: PlanTimePresenter(interactor: interactor, router: CoreRouter(router: router, builder: self), delegate: delegate))
    }
}

extension CoreRouter {
    func showPlanTimeView(delegate: PlanWorkoutDelegate) {
        router.showScreen(.push) { router in
            builder.planTimeView(router: router, delegate: delegate)
        }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    let editor = PlanEditor(interactor: builder.interactor, plan: .mock, isNew: false)
    return RouterView { router in
        builder.planTimeView(router: router, delegate: PlanWorkoutDelegate(editor: editor, dayId: editor.plan.workoutTemplates[0].id))
    }
}
