import SwiftUI

struct HabitsDelegate {

}

/// One habit, day by day, a month at a time.
struct HabitsView: View {

    @State var presenter: HabitsPresenter
    let delegate: HabitsDelegate

    private let columns = Array(repeating: GridItem(.flexible(), spacing: Spacing.xs), count: 7)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.m) {
                ProgressStrip(items: Habit.allCases.map(item)) { id in
                    if let habit = Habit(rawValue: id) { presenter.onHabitPicked(habit) }
                }
                ProgressHeadline(
                    figure: presenter.keptCount.formatted(),
                    unit: presenter.keptCount == 1 ? String(localized: "day") : String(localized: "days"),
                    side: String(localized: "of \(presenter.month.elapsed) days"),
                    sideDetail: presenter.isThisMonth ? String(localized: "so far this month") : nil
                )
                monthPicker
                calendar
                if let streak = presenter.streakText {
                    ProgressNote(title: streak, detail: String(localized: "A rest day is never a gap."))
                }
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
        }
        .scrollIndicators(.hidden)
        .background(Color.canvas)
        .navigationTitle("Habits")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Every Day", systemImage: Symbol.set) { presenter.onEveryDayPressed() }
                } label: {
                    Image(systemName: Symbol.more)
                }
                .accessibilityLabel("More")
            }
        }
        .modifier(HabitFoot(presenter: presenter))
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    private func item(_ habit: Habit) -> ProgressStrip.Item {
        ProgressStrip.Item(
            id: habit.rawValue,
            name: habit.name,
            figure: presenter.count(of: habit).formatted(),
            isPicked: habit == presenter.habit
        )
    }

    private var monthPicker: some View {
        HStack {
            Button("Month Before", systemImage: Symbol.back) { presenter.onMonthPressed(by: -1) }
                .buttonStyle(.plateRoundOnCanvas)
            Text(presenter.month.start, format: .dateTime.month(.wide).year())
                .plateFont(.plateTitle)
                .frame(maxWidth: .infinity)
            Button("Month After", systemImage: "chevron.right") { presenter.onMonthPressed(by: 1) }
                .buttonStyle(.plateRoundOnCanvas)
                .disabled(presenter.isThisMonth)
        }
    }

    private var calendar: some View {
        LazyVGrid(columns: columns, spacing: Spacing.xs) {
            ForEach(Array(presenter.weekdays.enumerated()), id: \.offset) { _, name in
                Text(verbatim: name).plateFont(.noteStrong).foregroundStyle(.inkSecondary)
            }
            .accessibilityHidden(true)
            ForEach(0..<presenter.month.leading, id: \.self) { _ in
                Color.clear.accessibilityHidden(true)
            }
            ForEach(presenter.month.days, id: \.self) { day($0) }
        }
        // Seven share the width, so a day's number can only grow so far.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func day(_ day: Date) -> some View {
        let isKept = presenter.isKept(day)
        return ZStack {
            if isKept {
                Image(systemName: Symbol.selected).plateFont(.detailStrong)
            } else {
                Text(day, format: .dateTime.day())
                    .plateFont(.detail)
                    .foregroundStyle(.inkSecondary)
                    .opacity(presenter.isAhead(day) ? PlateMetrics.leftOut : 1)
            }
        }
        .frame(maxWidth: .infinity, minHeight: PlateMetrics.target)
        .plateSurface(isKept ? .done : .surface, isRinged: presenter.isToday(day), radius: Radius.m)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(day, format: .dateTime.weekday(.wide).month(.wide).day()))
        .accessibilityValue(isKept ? Text(verbatim: presenter.habit.name) : Text("Nothing logged"))
        .accessibilityHidden(presenter.isAhead(day))
    }
}

private struct HabitFoot: ViewModifier {
    let presenter: HabitsPresenter

    func body(content: Content) -> some View {
        if let title = presenter.actionTitle {
            content.footAction(title, symbol: presenter.actionSymbol) { presenter.onActionPressed() }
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
