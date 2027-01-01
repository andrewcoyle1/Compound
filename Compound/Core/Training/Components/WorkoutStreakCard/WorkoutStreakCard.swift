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
            Text("This Week")
                .plateFont(.plateTitle)
                .padding(.trailing, Spacing.xl)
            AdaptiveStack(spacing: Spacing.s) {
                Figure(streak.sessionsThisWeek.formatted(), unit: presenter.ofGoalText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: presenter.leftText)
                    .plateFont(.noteStrong)
                    .foregroundStyle(.inkSecondary)
            }
            .accessibilityElement(children: .combine)
            WeekPlateBar(plates: presenter.plates, goal: streak.goal, spoken: presenter.thisWeekText)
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
