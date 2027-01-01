//
//  YourWeeksView.swift
//  Compound
//

import SwiftUI

struct YourWeeksView: View {

    @State var presenter: YourWeeksPresenter

    private static let barHeight: CGFloat = 48

    var body: some View {
        let weeks = presenter.weeks
        ScrollView {
            if weeks.isEmpty {
                EmptyPlate(
                    title: String(localized: "No Weeks Yet"),
                    detail: String(localized: "Your first full week shows up here once it is over."),
                    scene: .bar
                )
                .padding(.horizontal, Spacing.l)
            } else {
                PlateGrid {
                    ForEach(Array(weeks.enumerated()), id: \.element.id) { index, week in
                        plate(week).settles(index)
                    }
                }
                .padding(.horizontal, Spacing.l)
                .padding(.vertical, Spacing.m)
            }
        }
        .background(Color.canvas)
        .navigationTitle("Your Weeks")
        .navigationSubtitle(weeks.isEmpty ? "" : String(localized: "Tap a week to play it again"))
        .modifier(PlayLastWeek(weeks: weeks, onPlay: presenter.onWeekPressed))
        .onAppear { presenter.onViewAppear() }
    }

    private func plate(_ week: YourWeeksPresenter.Week) -> some View {
        Button {
            presenter.onWeekPressed(week)
        } label: {
            VStack(alignment: .leading, spacing: Spacing.s) {
                Text(week.start, format: .dateTime.month(.abbreviated).day())
                    .plateFont(.detailStrong)
                    .foregroundStyle(.inkSecondary)
                Spacer(minLength: 0)
                HStack(alignment: .bottom, spacing: Spacing.xs) {
                    let most = Double(max(week.sets.max() ?? 0, 1))
                    ForEach(Array(week.sets.enumerated()), id: \.offset) { index, sets in
                        RisingBar(
                            fraction: max(Double(sets) / most, 0.1),
                            index: index,
                            color: sets > 0 ? Color.Metric.workouts : .inkQuaternary,
                            radius: Radius.s
                        )
                    }
                }
                .frame(height: Self.barHeight)
                .accessibilityHidden(true)
                Figure(week.sessions.formatted(), unit: String(localized: "of \(week.goal) workouts"))
                Text("\(week.loggedDays) days logged")
                    .plateFont(.note)
                    .foregroundStyle(.inkSecondary)
            }
            .padding(PlateMetrics.padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .plateSurface()
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Plays that week again")
    }
}

/// The foot card, once there is a week to play.
private struct PlayLastWeek: ViewModifier {
    let weeks: [YourWeeksPresenter.Week]
    let onPlay: (YourWeeksPresenter.Week) -> Void

    func body(content: Content) -> some View {
        if let latest = weeks.first {
            content.footCard(foldsBesideTab: true) {
                FootFigure(
                    figure: weeks.filter(\.isFull).count.formatted(),
                    unit: String(localized: "of \(weeks.count)"),
                    detail: String(localized: "full weeks")
                ) {
                    Button("Play", systemImage: Symbol.start) { onPlay(latest) }
                        .buttonStyle(.platePrimary)
                }
            }
        } else {
            content
        }
    }
}

extension CoreBuilder {
    func yourWeeksView(router: AnyRouter) -> some View {
        YourWeeksView(
            presenter: YourWeeksPresenter(interactor: interactor, router: CoreRouter(router: router, builder: self))
        )
    }
}

extension CoreRouter {
    func showYourWeeksView() {
        router.showScreen(.push) { router in
            builder.yourWeeksView(router: router)
        }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.yourWeeksView(router: router)
    }
}
