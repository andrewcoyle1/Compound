//
//  ExerciseDetailView.swift
//  Compound
//
//  Created by Cursor on 07/02/2026.
//

import SwiftUI

struct ExerciseDetailDelegate { }

/// Every set of one lift, a workout to a plate, under the best that was ever lifted.
struct ExerciseDetailView: View {

    @State var presenter: ExerciseDetailPresenter
    let delegate: ExerciseDetailDelegate

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Spacing.m) {
                if !presenter.hasLoaded {
                    LoadingPlates()
                } else if presenter.workouts.isEmpty {
                    EmptyPlate(
                        title: String(localized: "No sets yet"),
                        detail: String(localized: "Finish a workout with \(presenter.name) in it and every set lands here."),
                        actionTitle: String(localized: "Start Workout")
                    ) { presenter.onAddPressed() }
                } else {
                    filled
                }
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
        }
        .scrollIndicators(.hidden)
        .foregroundStyle(.inkPrimary)
        .background(Color.canvas)
        .navigationTitle(Text(verbatim: presenter.name))
        .navigationBarTitleDisplayMode(.inline)
        .onFirstTask { await presenter.onAppear() }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    @ViewBuilder
    private var filled: some View {
        if let latest = presenter.latestText {
            PlateCard(
                title: String(localized: "One rep, estimated"),
                figure: latest,
                unit: presenter.unitText,
                method: .estimatedOneRepMax
            ) {
                if presenter.points.count > 1 {
                    TrendLine(points: presenter.points, color: Color.Metric.exercises)
                        .frame(height: ChartHeight.compact / 2)
                        .accessibilityHidden(true)
                }
            }
            .settles(0)
        }
        let bests = presenter.bests
        if !bests.isEmpty {
            PlateGrid(columns: 3) {
                ForEach(Array(bests.enumerated()), id: \.element.id) { index, best in
                    PlateCard(
                        title: best.reps == 1 ? String(localized: "Heaviest") : String(localized: "For \(best.reps)+ reps"),
                        figure: presenter.weightText(best.kilograms),
                        unit: presenter.unitText,
                        detail: best.date.formatted(.dateTime.month(.abbreviated).day().year(.twoDigits))
                    )
                    .settles(index + 1)
                }
            }
        }
        ForEach(presenter.workouts) { workout in
            Button { presenter.onWorkoutPressed(workout) } label: { plate(workout) }
                .buttonStyle(.platePress)
                .accessibilityElement(children: .combine)
        }
    }

    private func plate(_ workout: LiftWorkout) -> some View {
        let best = workout.best?.id
        return VStack(alignment: .leading, spacing: Spacing.s) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
                Text(workout.date, format: .dateTime.weekday(.abbreviated).month(.abbreviated).day().year())
                    .plateFont(.plateTitle)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: workout.session.name)
                    .plateFont(.note)
                    .foregroundStyle(.inkSecondary)
                    .lineLimit(1)
            }
            FlowLayout(spacing: Spacing.xs) {
                ForEach(workout.sets) { logged in
                    setFace(logged, isBest: logged.id == best)
                }
            }
        }
        .padding(PlateMetrics.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface()
    }

    /// The day's best is in the done color. A warm-up is gray with its W, as in the workout.
    private func setFace(_ logged: LiftWorkout.LoggedSet, isBest: Bool) -> some View {
        HStack(spacing: Spacing.xs) {
            if logged.set.isWarmup { Text("W", comment: "A warm-up set, beside its figures").plateFont(.noteStrong) }
            Text(verbatim: presenter.setText(logged.set, of: logged.exercise)).plateFont(.figureMini)
        }
        .foregroundStyle(logged.set.isWarmup || logged.set.isSubSet ? Color.inkSecondary : .inkPrimary)
        .padding(.horizontal, Spacing.m)
        .padding(.vertical, Spacing.s)
        .background(isBest ? Color.doneArea : .quietFill, in: .rect(cornerRadius: Radius.m, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spoken(logged, isBest: isBest)))
    }

    private func spoken(_ logged: LiftWorkout.LoggedSet, isBest: Bool) -> String {
        let figures = presenter.spokenText(logged.set, of: logged.exercise)
        if logged.set.isWarmup { return String(localized: "Warm-up, \(figures)") }
        return isBest ? String(localized: "\(figures), the best of the day") : figures
    }
}

#Preview {
    let interactor = CoreInteractor(container: DevPreview.shared.container())
    let builder = CoreBuilder(interactor: interactor)
    let lift = interactor.workoutSessions.first?.exercises.first
    RouterView { router in
        builder.exerciseDetailView(
            router: router,
            delegate: ExerciseDetailDelegate(),
            templateId: lift?.templateId ?? "1",
            name: lift?.name ?? "Bench Press"
        )
    }
}

extension CoreBuilder {

    func exerciseDetailView(router: AnyRouter, delegate: ExerciseDetailDelegate, templateId: String, name: String) -> some View {
        ExerciseDetailView(
            presenter: ExerciseDetailPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                templateId: templateId,
                name: name
            ),
            delegate: delegate
        )
    }
}

extension CoreRouter {

    /// `themeColor` is what the routers that open it ask with; lifts have one color.
    func showExerciseDetailView(templateId: String, name: String, delegate: ExerciseDetailDelegate, themeColor: Color? = nil) {
        router.showScreen(.push) { router in
            builder.exerciseDetailView(router: router, delegate: delegate, templateId: templateId, name: name)
        }
    }
}
