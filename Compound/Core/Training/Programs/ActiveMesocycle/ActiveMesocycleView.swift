import SwiftUI

struct ActiveMesocycleDelegate {
    var mesocycle: Mesocycle

    var eventParameters: [String: Any]? {
        nil
    }
}

/// The plan on the Training tab: a ring for each round, the next workout big, and the rest of its round
/// three across. It's a queue, so it says what is next, never a weekday.
struct ActiveMesocycleView: View {

    let presenter: ActiveMesocyclePresenter
    let mesocycle: Mesocycle

    var body: some View {
        let items = presenter.microcycleItems(mesocycle: mesocycle)
        let marks = presenter.marks(of: mesocycle)
        VStack(spacing: PlateMetrics.gap) {
            RoundRings(
                rounds: presenter.rings(of: mesocycle),
                selection: Binding(
                    get: { presenter.displayedCycleIndex + 1 },
                    set: { presenter.onCycleSelected($0 - 1) }
                ),
                spoken: { String(localized: "Round \($0)") }
            )
            .padding(.vertical, Spacing.xs)
            if let picked = presenter.picked(in: items) {
                big(picked, in: items, marks: marks[picked.slot?.position ?? 0] ?? [])
                    .id(picked.id)
                    .settles(0)
            }
            let others = presenter.others(in: items)
            PlateGrid(columns: others.count > 2 ? 3 : 2) {
                ForEach(Array(others.enumerated()), id: \.element.id) { index, item in
                    small(item, in: items, marks: marks[item.slot?.position ?? 0] ?? [])
                        .settles(index + 1)
                }
            }
        }
        .reducedMotionAnimation(.plate, value: presenter.picked(in: items)?.id)
    }

    private func big(_ item: MicrocycleItem, in items: [MicrocycleItem], marks: [RoundMark]) -> some View {
        let planned = presenter.planned(item)
        return BigWorkoutPlate(
            label: presenter.label(of: item, in: items),
            name: item.workoutTemplate.name,
            imageName: planned.artName,
            isRinged: item.id == presenter.next(in: items)?.id,
            isPast: item.isCompleted || item.isSkipped,
            marks: marks
        ) {
            presenter.onBigPressed(item)
        } middle: {
            WorkoutMuscleList(muscles: WorkoutMuscle.top(of: planned))
        }
        .contextMenu { actions(item, in: items) }
    }

    @ViewBuilder
    private func small(_ item: MicrocycleItem, in items: [MicrocycleItem], marks: [RoundMark]) -> some View {
        if item.isRest {
            RestPlate(isTaken: item.isCompleted, isEnabled: item.canToggleRest) { presenter.onRestDayPressed(item) }
        } else {
            SmallWorkoutPlate(
                number: presenter.number(of: item, in: items),
                name: item.workoutTemplate.name,
                imageName: item.workoutTemplate.artName,
                badge: item.isCompleted ? .done : item.isSkipped ? .skipped : nil,
                hasRestAfter: presenter.restAfter(item, in: items) != nil,
                isRinged: item.id == presenter.next(in: items)?.id
            ) {
                presenter.onItemPicked(item)
            } foot: {
                RoundPips(marks: marks)
            }
            .contextMenu { actions(item, in: items) }
        }
    }

    @ViewBuilder
    private func actions(_ item: MicrocycleItem, in items: [MicrocycleItem]) -> some View {
        Button("Open", systemImage: Symbol.workout) { presenter.onBigPressed(item) }
        if item.canSkip {
            Button("Skip", systemImage: Symbol.skip) { presenter.onSkipPressed(item) }
        }
        if let rest = presenter.restAfter(item, in: items), rest.canToggleRest {
            Button(rest.isCompleted ? "Rest Day Not Taken" : "Rest Day Taken", systemImage: Symbol.restDay) {
                presenter.onRestDayPressed(rest)
            }
        }
    }
}

/// How long the big one takes, and the way into it.
struct ActiveMesocycleFoot: View {

    let presenter: ActiveMesocyclePresenter
    let mesocycle: Mesocycle
    let onStartEmptyWorkout: () -> Void

    var body: some View {
        if let item = presenter.picked(in: presenter.microcycleItems(mesocycle: mesocycle)) {
            FootFigure(
                figure: presenter.footFigure(of: item),
                detail: presenter.footDetail(of: item),
                foldedDetail: presenter.footSets(of: item),
                // In an easy round, what it cuts and why.
                method: presenter.isDeloadCycle && !item.isCompleted ? .mesocycleDeload : nil
            ) {
                Button("Start Empty Workout", systemImage: Symbol.quickStart, action: onStartEmptyWorkout)
                    .buttonStyle(.plateRound)
                    .leftOutWhenFolded()
                if presenter.canStart(item) {
                    Button(presenter.isUnderWay(item) ? "Resume" : "Start") { presenter.onStartPressed(item) }
                        .buttonStyle(.platePrimary)
                } else {
                    Button("Open") { presenter.onBigPressed(item) }
                        .buttonStyle(.plateQuiet)
                }
            }
        }
    }
}

/// The plan on a page of its own, for previews and screenshots.
private struct ActiveMesocyclePage: View {
    @State var presenter: ActiveMesocyclePresenter
    let mesocycle: Mesocycle

    var body: some View {
        ScrollView {
            ActiveMesocycleView(presenter: presenter, mesocycle: mesocycle)
                .padding(.horizontal, Spacing.l)
        }
        .background(Color.canvas)
        .footCard { ActiveMesocycleFoot(presenter: presenter, mesocycle: mesocycle) { } }
    }
}

extension CoreBuilder {

    func activeMesocycleView(router: AnyRouter, delegate: ActiveMesocycleDelegate) -> some View {
        ActiveMesocyclePage(
            presenter: ActiveMesocyclePresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            mesocycle: delegate.mesocycle
        )
    }

}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.activeMesocycleView(router: router, delegate: ActiveMesocycleDelegate(mesocycle: .mock))
    }
}
