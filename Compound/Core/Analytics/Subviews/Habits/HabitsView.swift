import SwiftUI

struct HabitsDelegate {

}

/// Weigh-ins, workouts and food: each week a tube, filled to the line at enough.
struct HabitsView: View {

    @State var presenter: HabitsPresenter
    let delegate: HabitsDelegate

    var body: some View {
        Group {
            if presenter.isNew { nothingYet } else { weeks }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { menu }
        }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    // MARK: - The weeks

    private var weeks: some View {
        PlanPage(title: String(localized: "Habits"), subtitle: presenter.subtitle) {
            if presenter.habits.count > 1 {
                SegmentPills(
                    options: presenter.habits,
                    selection: Binding { presenter.habit } set: { presenter.onHabitPicked($0) },
                    title: \.name
                )
            }
            VStack(alignment: .leading, spacing: 0) {
                Figure(presenter.week.count.formatted(), unit: presenter.enoughText, font: .hero)
                Text(verbatim: presenter.standing).plateFont(.body).foregroundStyle(.inkSecondary)
            }
            .accessibilityElement(children: .combine)
            WeekTubes(tubes: presenter.weeks.map(tube), enough: presenter.week.enough) { id in
                if let week = presenter.weeks.first(where: { $0.id == id }) { presenter.onWeekPressed(week) }
            }
            .padding(.vertical, Spacing.xs)
            if presenter.weeks.contains(where: { $0.shorts > 0 || $0.isFilled }) { TubeLegend() }
            WeekDays(days: HabitDays.days(of: presenter.week, presenter: presenter)) { presenter.onDayPressed($0) }
            ProgressNote(symbol: Symbol.coach, title: presenter.note.title, detail: presenter.note.detail, method: presenter.noteMethod)
            help
            if !presenter.week.isNow {
                Button("Back to This Week") { presenter.onThisWeekPressed() }.buttonStyle(PlateCanvasStyle())
            }
        }
        .modifier(HabitFoot(presenter: presenter))
    }

    /// What there is to do about it, where there is something.
    @ViewBuilder
    private var help: some View {
        if presenter.habit == .weighedIn {
            ChoiceRow(
                title: String(localized: "Remind Me to Weigh In"),
                detail: presenter.reminderTime.map { String(localized: "at \($0)") } ?? String(localized: "off"),
                symbol: Symbol.notifications, isPicked: false
            ) { presenter.onReminderPressed() }
        } else if presenter.habit == .loggedFood, let late = presenter.lateDay {
            ChoiceRow(
                title: String(localized: "\(presenter.lateName) gets away"),
                detail: String(localized: "logged \(late.kept) of the last \(late.weeks)"),
                symbol: Symbol.calendar, isPicked: false
            ) { presenter.onLateDayPressed() }
        } else if presenter.habit == .trained {
            training
        }
    }

    @ViewBuilder
    private var training: some View {
        if let plan = presenter.trainingPlan {
            ChoiceRow(title: plan.title, detail: plan.detail, symbol: Symbol.duration, isPicked: false) {
                presenter.onTrainingPlanPressed(.when)
            }
            ChoiceRow(
                title: presenter.identity.map { $0.prefix(1).uppercased() + $0.dropFirst() } ?? String(localized: "Who are you becoming?"),
                detail: nil, symbol: Symbol.profile, isPicked: false
            ) { presenter.onTrainingPlanPressed(.who) }
        } else if presenter.offersTrainingPlan {
            ChoiceRow(
                title: String(localized: "Pick Your Days"), detail: String(localized: "A day and a moment make the next one easier to start."),
                symbol: Symbol.calendar, isPicked: false
            ) { presenter.onTrainingPlanPressed(.when) }
        }
        if presenter.log.first(.trained) != nil {
            ProgressNote(
                symbol: Symbol.spareWeek, title: presenter.spares.title, detail: presenter.spares.detail, method: .weeklySessionGoal
            )
        }
    }

    private func tube(_ week: HabitWeek) -> WeekTubes.Tube {
        WeekTubes.Tube(
            id: week.id,
            count: week.count,
            label: presenter.label(week),
            isEnough: week.isEnough,
            isAway: week.isAway && !week.isEnough,
            isPicked: week.id == presenter.picked,
            shorts: week.shorts,
            filled: week.isFilled ? max(0, week.enough - week.count) : 0,
            spoken: presenter.spoken(week)
        )
    }

    // MARK: - Nothing yet

    private var nothingYet: some View {
        PlanPage(title: String(localized: "Habits"), subtitle: String(localized: "nothing here yet")) {
            StageTitle(title: String(localized: "Three small things"))
            Text("Each one makes the app know you better.").plateFont(.body).foregroundStyle(.inkSecondary)
            ForEach(presenter.habits) { habit in
                Button { presenter.start(habit) } label: { starter(habit) }
                    .buttonStyle(.platePress)
                    .accessibilityElement(children: .combine)
            }
        }
        .modifier(HabitFoot(presenter: presenter))
    }

    private func starter(_ habit: Habit) -> some View {
        HStack(spacing: Spacing.l) {
            Image(systemName: habit.symbol).plateFont(.figure).frame(width: PlateMetrics.target).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                switch habit {
                case .weighedIn:
                    Text("Step on the scale").plateFont(.title)
                    Text("so your trend is real").plateFont(.detail).foregroundStyle(.inkSecondary)
                case .trained:
                    Text("Train").plateFont(.title)
                    Text("so your weights go up").plateFont(.detail).foregroundStyle(.inkSecondary)
                case .loggedFood:
                    Text("Log your food").plateFont(.title)
                    Text("so your burn is measured").plateFont(.detail).foregroundStyle(.inkSecondary)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(Spacing.l)
        .plateSurface(.missing)
    }

    // MARK: - The menu

    private var menu: some View {
        Menu {
            Button("This Year", systemImage: Symbol.calendar) { presenter.onYearPressed() }
            Button("What the Line Means", systemImage: Symbol.info) { presenter.onLinePressed() }
            Menu("On This Screen", systemImage: Symbol.shown) {
                ForEach(Habit.allCases) { habit in
                    Toggle(habit.name, isOn: Binding { presenter.isShown(habit) } set: { isShown in
                        Task { await presenter.onShownChanged(habit, isShown: isShown) }
                    })
                }
            }
        } label: {
            Image(systemName: Symbol.more)
        }
        .accessibilityLabel("More")
    }
}

/// What the beads are.
private struct TubeLegend: View {
    var body: some View {
        AdaptiveStack(spacing: Spacing.l) {
            key(Text("whole")) { TubeBead(kind: .whole) }
            key(Text("ten minutes")) { TubeBead(kind: .short) }
            key(Text("filled by a spare")) { TubeBead(kind: .spare) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityHidden(true)
    }

    private func key(_ words: Text, @ViewBuilder bead: () -> TubeBead) -> some View {
        HStack(spacing: Spacing.xs) {
            bead().frame(width: 34, height: 18)
            words.plateFont(.note).foregroundStyle(.inkSecondary)
        }
    }
}

/// A week's days, as the strip draws them.
@MainActor
enum HabitDays {
    static func days(of week: HabitWeek, presenter: HabitsPresenter, ringed: Date? = nil) -> [WeekDays.Day] {
        week.days.map { day in
            let isKept = week.isKept(day)
            var isHalf = false
            if !isKept, presenter.habit == .loggedFood, case .half = presenter.log.foodDay(day) { isHalf = true }
            let name = day.formatted(.dateTime.weekday(.wide).month(.wide).day())
            let state = isKept ? String(localized: "done") : isHalf ? String(localized: "half logged") : String(localized: "nothing logged")
            return WeekDays.Day(
                id: day,
                letter: day.formatted(.dateTime.weekday(.narrow)),
                mark: isKept ? .done : isHalf ? .half : .empty,
                isRinged: day == ringed,
                isButton: ringed == nil && presenter.canOpen(day),
                spoken: "\(name), \(state)"
            )
        }
    }
}

private struct HabitFoot: ViewModifier {
    let presenter: HabitsPresenter

    func body(content: Content) -> some View {
        if presenter.hasAction {
            content.footAction(presenter.actionTitle, symbol: presenter.actionSymbol) { presenter.onActionPressed() }
        } else {
            content
        }
    }
}

extension CoreBuilder {

    func habitsView(router: AnyRouter, delegate: HabitsDelegate) -> some View {
        HabitsView(
            presenter: HabitsPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            delegate: delegate
        )
    }

}

extension CoreRouter {

    func showHabitsView(delegate: HabitsDelegate) {
        router.showScreen(.push) { router in
            builder.habitsView(router: router, delegate: delegate)
        }
    }

}

#Preview {
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    let delegate = HabitsDelegate()

    return RouterView { router in
        builder.habitsView(router: router, delegate: delegate)
    }

}
