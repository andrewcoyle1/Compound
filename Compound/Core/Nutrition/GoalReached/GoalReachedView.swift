//
//  GoalReachedView.swift
//  Compound
//

import SwiftUI

/// The goal was reached. One thing is picked already, holding it, and what to eat for each shows before it
/// is set.
struct GoalReachedView: View {
    @State var presenter: GoalReachedPresenter

    var body: some View {
        PlanPage(title: String(localized: "Your Goal"), subtitle: presenter.subtitle) {
            if presenter.goal == nil {
                ProgressNote(
                    symbol: Symbol.goal,
                    title: String(localized: "No Goal to Pick Up From"),
                    detail: String(localized: "Set one in your plan.")
                )
            } else {
                headline
                if presenter.plan.saved == nil { choices } else { afterwards }
                if let kcal = presenter.eatKcal { eat(kcal) }
                if presenter.plan.saved == nil, presenter.picked != .maintain {
                    Button("Change How Far or How Fast") { presenter.onChangePressed() }.buttonStyle(PlateCanvasStyle())
                }
            }
        }
        .footCard(phase: presenter.plan.saved == nil, foldsBesideTab: true, staysWhole: presenter.goal == nil) { foot.disabled(presenter.plan.isSaving) }
        .reducedMotionAnimation(.plate, value: presenter.picked)
        .onAppear { presenter.onViewAppear() }
    }

    // MARK: - What was done

    private var headline: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            VStack(alignment: .leading, spacing: 0) {
                if presenter.isWeightHidden {
                    Text("You got there.").plateFont(.footFigure)
                } else {
                    Figure(presenter.figure, unit: String(localized: "\(presenter.unitLabel). You got there."), font: .hero, unitColor: .inkPrimary)
                }
                HStack(spacing: Spacing.xs) {
                    Text(verbatim: presenter.summary).plateFont(.detailStrong).foregroundStyle(.inkSecondary)
                    MethodInfoButton(.goalBand, color: .inkSecondary)
                }
            }
            if presenter.points.count > 1, !presenter.isWeightHidden {
                TrendLine(points: presenter.points, color: .Metric.scaleWeight)
                    .frame(height: ChartHeight.compact)
                    .reachesEdges()
                    .accessibilityHidden(true)
            }
        }
    }

    private var choices: some View {
        VStack(spacing: PlateMetrics.gap) {
            ForEach(presenter.choices, id: \.self) { choice in
                ChoiceRow(
                    title: presenter.title(of: choice),
                    detail: presenter.detail(of: choice),
                    symbol: presenter.symbol(of: choice),
                    isPicked: presenter.picked == choice
                ) { presenter.onChoicePressed(choice) }
            }
        }
    }

    @ViewBuilder
    private var afterwards: some View {
        ProgressNote(symbol: Symbol.selected, title: presenter.title(of: presenter.picked), detail: presenter.detail(of: presenter.picked))
        ProgressNote(
            symbol: Symbol.scaleWeight,
            title: String(localized: "The scale may jump first"),
            detail: String(localized: "Another amount of food changes how much water you carry. Go by your trend, not one weigh-in.")
        )
        if presenter.picked == .maintain {
            ProgressNote(
                symbol: Symbol.goal,
                title: String(localized: "We'll say if it drifts"),
                detail: String(localized: "Progress tells you when your trend leaves that range. Nothing changes by itself.")
            )
        }
    }

    private func eat(_ kcal: Int) -> some View {
        HStack(spacing: Spacing.s) {
            VStack(alignment: .leading, spacing: 0) {
                Text(presenter.plan.saved?.startsToday == true ? "Eat from today" : "Eat from tomorrow").plateFont(.plateTitle)
                if let change = presenter.eatChange { Text(verbatim: change).plateFont(.detail).foregroundStyle(.inkSecondary) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Figure(kcal.formatted(), unit: "kcal", font: .figureLarge)
        }
        .padding(Spacing.l)
        .plateSurface()
        .accessibilityElement(children: .combine)
    }

    // MARK: - The foot

    @ViewBuilder
    private var foot: some View {
        if presenter.goal == nil {
            EmptyView()
        } else if presenter.plan.saved == nil {
            Button { Task { await presenter.onSetPressed() } } label: {
                Label { Text(verbatim: presenter.setTitle) } icon: { Image(systemName: Symbol.selected) }
            }
            .buttonStyle(.platePrimaryWide)
            .accessibilityIdentifier("GoalReached.set")
        } else {
            PlateButtonPair {
                if presenter.canUndo {
                    Button("Undo", systemImage: Symbol.undo) { Task { await presenter.onUndoPressed() } }
                        .buttonStyle(.plateQuietWide)
                        .leftOutWhenFolded()
                }
                Button("Done", systemImage: Symbol.selected) { presenter.onDonePressed() }.buttonStyle(.platePrimaryWide)
            }
        }
    }
}
