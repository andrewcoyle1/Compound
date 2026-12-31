//
//  ProgressCarouselView.swift
//  Compound
//

import SwiftUI

/// The week at once: each day against its targets, today's food, the energy balance, the week's training and
/// the latest records. Each has a choice of what it is measured against.
struct ProgressCarouselView<WeeklyNutrition: View>: View {
    @State var presenter: ProgressCarouselPresenter
    @ViewBuilder var weeklyNutrition: () -> WeeklyNutrition

    var body: some View {
        PlanPage(title: String(localized: "This Week"), subtitle: "") {
            weeklyNutrition()
            DailyNutritionCard(presenter: presenter)
            EnergyBalanceCard(presenter: presenter)
            WeeklyWorkoutsCard(presenter: presenter)
            RecentRecordsCard(presenter: presenter)
        }
        .task {
            await presenter.load()
        }
    }
}

/// One part of the week: its name, what it is measured against, and its figures on a plate.
struct WeekPart<Content: View, Choice: View>: View {
    let title: String
    var method: MethodInfo?
    @ViewBuilder var content: Content
    @ViewBuilder var choice: Choice

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            HStack {
                Text(verbatim: title).plateFont(.title).accessibilityAddTraits(.isHeader)
                Spacer(minLength: Spacing.s)
                if let method { MethodInfoButton(method, color: .inkSecondary) }
            }
            .padding(.top, Spacing.s)
            choice
            VStack(alignment: .leading, spacing: Spacing.m) { content }
                .padding(Spacing.l)
                .frame(maxWidth: .infinity, alignment: .leading)
                .plateSurface()
        }
    }
}

extension CoreRouter {
    func showThisWeekView() {
        router.showScreen(.push) { router in
            builder.progressCarouselView(router: router)
        }
    }
}

extension CoreBuilder {
    func progressCarouselView(router: AnyRouter) -> some View {
        ProgressCarouselView(presenter: ProgressCarouselPresenter(interactor: interactor)) {
            self.nutritionTargetChartView(router: router)
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    RouterView { router in
        builder.progressCarouselView(router: router)
    }
}
