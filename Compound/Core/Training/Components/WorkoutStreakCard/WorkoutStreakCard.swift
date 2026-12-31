//
//  WorkoutStreakCard.swift
//  Compound
//
//  Created by Andrew Coyle on 13/03/2026.
//

import SwiftUI

struct WorkoutStreakDelegate {
    
}

struct WorkoutStreakCard: View {
    
    @State var presenter: WorkoutStreakPresenter
    let delegate: WorkoutStreakDelegate

    var body: some View {
        let streak = presenter.streak
        VStack(alignment: .leading, spacing: Spacing.m) {
            HStack(alignment: .firstTextBaseline) {
                Text("This Week")
                    .plateFont(.plateTitle)
                Spacer(minLength: Spacing.s)
                stateLabel(streak.state)
            }
            .padding(.trailing, Spacing.xl)
            Figure(streak.sessionsThisWeek.formatted(), unit: presenter.ofGoalText)
                .accessibilityLabel(Text(verbatim: presenter.thisWeekText))
            days
            Text(verbatim: presenter.recordText)
                .plateFont(.note)
                .foregroundStyle(.inkSecondary)
        }
        .padding(PlateMetrics.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface()
        .overlay(alignment: .topTrailing) {
            MethodInfoButton(.weeklySessionGoal, color: .inkSecondary)
                .frame(width: PlateMetrics.target, height: PlateMetrics.target)
        }
    }

    @ViewBuilder
    private func stateLabel(_ state: WeeklyStreak.State) -> some View {
        switch state {
        case .atRisk:
            Label { Text("At Risk") } icon: { WarningMark() }
                .plateFont(.noteStrong)
        case .met:
            Label("Goal Met", systemImage: Symbol.selected)
                .plateFont(.noteStrong)
        case .onTrack, .none:
            EmptyView()
        }
    }

    /// A block for each day, filled where a workout was finished, with a ring on today.
    private var days: some View {
        let calendar = Calendar.current
        let startOfWeek = presenter.startOfWeek
        let trained = presenter.workoutDaysThisWeek
        return HStack(spacing: Spacing.s) {
            ForEach(0..<7, id: \.self) { index in
                let day = calendar.date(byAdding: .day, value: index, to: startOfWeek) ?? startOfWeek
                let isTrained = trained.contains(day)
                let isToday = calendar.isDateInToday(day)
                VStack(spacing: Spacing.xs) {
                    ZStack {
                        RoundedRectangle(cornerRadius: Radius.m, style: .continuous)
                            .fill(.quietFill)
                        RisingBar(fraction: isTrained ? 1 : 0, index: index, color: Color.Metric.workouts)
                        if isTrained {
                            Image(systemName: Symbol.selected)
                                .plateFont(.noteStrong)
                                .foregroundStyle(.onMetric)
                        }
                        if isToday {
                            RoundedRectangle(cornerRadius: Radius.m, style: .continuous)
                                .strokeBorder(.tint, lineWidth: PlateMetrics.ring)
                        }
                    }
                    .frame(height: PlateMetrics.dayRing)
                    Text(verbatim: calendar.veryShortWeekdaySymbols[calendar.component(.weekday, from: day) - 1])
                        .plateFont(.noteStrong)
                        .foregroundStyle(isToday ? .inkPrimary : .inkSecondary)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(day, format: .dateTime.weekday(.wide)))
                .accessibilityValue(isTrained ? Text("Workout logged") : Text("No workout"))
            }
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    let delegate = WorkoutStreakDelegate()
    
    RouterView { router in
        ScrollView {
            builder.workoutStreakCardView(
                router: router,
                delegate: delegate
            )
        }
    }
}

extension CoreBuilder {
    func workoutStreakCardView(router: AnyRouter, delegate: WorkoutStreakDelegate) -> some View {
        WorkoutStreakCard(
            presenter: WorkoutStreakPresenter(
                interactor: interactor,
                router: CoreRouter(
                    router: router,
                    builder: self
                )
            ),
            delegate: delegate
        )
    }
}
