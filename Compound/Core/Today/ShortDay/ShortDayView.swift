//
//  ShortDayView.swift
//  Compound
//

import SwiftUI

/// What is missing from yesterday: their usual meal in one tap, what they really ate, or nothing at all.
/// Adding comes before leaving out, because days left out teach the app nothing.
struct ShortDayView: View {
    let presenter: TodayPresenter
    let reading: ShortDayReading
    let onDone: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        SheetFrame {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text("What's missing?").plateFont(.title).accessibilityAddTraits(.isHeader)
                Text("Yesterday, \(reading.day.formatted(.dateTime.weekday(.wide)))")
                    .plateFont(.detail)
                    .foregroundStyle(.inkSecondary)
            }
            if let usual = reading.usualMeal {
                usualMeal(usual)
                Button("Add It to Yesterday", systemImage: Symbol.add) {
                    Task {
                        await presenter.onAddUsualMealPressed(reading)
                        closeIfAnswered()
                    }
                }
                .buttonStyle(.platePrimaryWide)
                ChoiceRow(
                    title: String(localized: "Log What I Ate"), detail: String(localized: "opens yesterday"),
                    symbol: Symbol.meal, isPicked: false, action: log
                )
            } else {
                Button("Log What I Ate", systemImage: Symbol.meal, action: log)
                    .buttonStyle(.platePrimaryWide)
            }
            ChoiceRow(
                title: String(localized: "Leave Yesterday Out"), detail: String(localized: "it won't count in your averages"),
                symbol: Symbol.hidden, isPicked: false
            ) {
                Task {
                    await presenter.onLeaveShortDayOutPressed(reading)
                    closeIfAnswered()
                }
            }
        }
        .disabled(presenter.isAnsweringShortDay)
    }

    private func usualMeal(_ usual: ShortDayReading.UsualMeal) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.m))
            : AnyLayout(HStackLayout(spacing: Spacing.l))
        return layout {
            RecipeArt(picture: reading.picture, size: RecipeArt.pageSize)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(verbatim: usual.title).plateFont(.plateTitle)
                Figure(usual.figures.calories.formatted(.number.precision(.fractionLength(0))), unit: "kcal")
                Text("the middle of your last \(usual.count)").plateFont(.note).foregroundStyle(.inkSecondary)
            }
            .accessibilityElement(children: .combine)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func log() {
        presenter.onLogShortDayPressed()
        onDone()
    }

    /// A failed save says so and leaves the sheet up.
    private func closeIfAnswered() {
        if presenter.shortDayDone != nil { onDone() }
    }
}

extension CoreRouter {
    func showShortDayView(presenter: TodayPresenter, reading: ShortDayReading, onGone: @escaping () -> Void) {
        // Half a screen of accessibility text cuts off the main button.
        let isTextHuge = UIApplication.shared.preferredContentSizeCategory.isAccessibilityCategory
        router.showScreen(.sheetConfig(config: isTextHuge ? .full : .half), onDidDismiss: onGone) { router in
            ShortDayView(presenter: presenter, reading: reading, onDone: { router.dismissScreen() })
        }
    }
}

#Preview("A missing dinner") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        ShortDayView(
            presenter: TodayPresenter(interactor: builder.interactor, router: CoreRouter(router: router, builder: builder)),
            reading: .mock, onDone: { }
        )
    }
}

#Preview("Nothing to guess") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        ShortDayView(
            presenter: TodayPresenter(interactor: builder.interactor, router: CoreRouter(router: router, builder: builder)),
            reading: ShortDayReading(day: ShortDayReading.mock.day, kcal: 1_300, missing: [], usualMeal: nil), onDone: { }
        )
    }
}
