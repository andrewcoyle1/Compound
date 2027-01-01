//
//  TrackerMoments.swift
//  Compound
//
//  The screens a workout has besides its sets: a hold, a pause, everything done, and nothing yet.
//

import SwiftUI

/// A timed set against the clock, filling the screen from the foot as it nears its aim.
struct HoldStage: View {
    let startedAt: Date
    let aim: Int?
    let lastTime: Int?

    var body: some View {
        VStack(spacing: Spacing.s) {
            Text("Holding").plateFont(.title)
            TimelineView(.periodic(from: startedAt, by: 1)) { context in
                Text(verbatim: Format.duration(max(0, context.date.timeIntervalSince(startedAt))))
                    .plateFont(.hero)
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
            HStack(spacing: Spacing.l) {
                if let aim { Text("aim for \(Format.duration(TimeInterval(aim)))").plateFont(.plateTitle) }
                if let lastTime {
                    HStack(spacing: Spacing.xs) {
                        Circle().fill(Color.doneMark).frame(width: Spacing.m, height: Spacing.m)
                        Text("last time").plateFont(.detail).foregroundStyle(.inkSecondary)
                        Text(verbatim: Format.duration(TimeInterval(lastTime))).plateFont(.figureMini)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .foregroundStyle(.inkPrimary)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// The soft orange behind a hold. It goes behind the whole screen.
struct HoldFill: View {
    let startedAt: Date
    let aim: Int?

    var body: some View {
        TimelineView(.periodic(from: startedAt, by: 1)) { context in
            // With nothing to aim for, a minute fills it.
            let share = min(1, max(0, context.date.timeIntervalSince(startedAt) + 1) / Double(max(1, aim ?? 60)))
            GeometryReader { geometry in
                Color.doneArea
                    .frame(height: geometry.size.height * share)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .reducedMotionAnimation(.linear(duration: 1), value: share)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

struct PausedStage: View {
    let clock: String

    var body: some View {
        VStack(spacing: Spacing.s) {
            Text("Paused").plateFont(.title)
            Text(verbatim: clock).plateFont(.hero).lineLimit(1).minimumScaleFactor(0.5)
            Text("The clock and your rest have both stopped")
                .plateFont(.body)
                .foregroundStyle(.inkSecondary)
                .multilineTextAlignment(.center)
        }
        .foregroundStyle(.inkPrimary)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// Every set logged: what was done, before it is finished.
struct AllDoneStage: View {
    let sets: Int
    let minutes: Int
    let exercises: [DoneExercise]
    /// A ten-minute workout: the minutes are the figure.
    var isShort = false
    let onExercise: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            VStack(alignment: .leading, spacing: 0) {
                if isShort {
                    Text(max(minutes, 1), format: .number).plateFont(.hero)
                    Text(minutes <= 1 ? "minute, and that's a workout" : "minutes, and that's a workout", comment: "Under the number of minutes, drawn large")
                        .plateFont(.title)
                } else {
                    Text(sets, format: .number).plateFont(.hero)
                    Text(sets == 1 ? "set, all done" : "sets, all done", comment: "Under the number of sets, drawn large")
                        .plateFont(.title)
                    Text("\(minutes) minutes").plateFont(.body).foregroundStyle(.inkSecondary)
                }
            }
            .accessibilityElement(children: .combine)
            HStack(spacing: Spacing.xs) {
                ForEach(exercises) { _ in Capsule().fill(Color.doneMark).frame(height: PlateMetrics.bar) }
            }
            .accessibilityHidden(true)
            PlateGrid {
                ForEach(exercises) { exercise in
                    Button { onExercise(exercise.id) } label: {
                        HStack(spacing: Spacing.s) {
                            LoggedExerciseArt(imageName: exercise.imageName, exerciseId: exercise.exerciseId).frame(width: 52, height: 52)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(verbatim: exercise.name).plateFont(.noteStrong).plateLines(4).minimumScaleFactor(0.8)
                                HStack(spacing: Spacing.xs) {
                                    Text(verbatim: exercise.figure).plateFont(.figureMini).plateLines(1).minimumScaleFactor(0.7)
                                    Image(systemName: Symbol.selected).plateFont(.noteStrong)
                                }
                            }
                            .multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                        .padding(Spacing.s)
                        .frame(maxHeight: .infinity)
                        .plateSurface(.done)
                    }
                    .buttonStyle(.platePress)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .foregroundStyle(.inkPrimary)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// An exercise with every set logged, by its best one.
struct DoneExercise: Identifiable, Equatable {
    let id: String
    let name: String
    let imageName: String?
    /// The library exercise it was made from.
    var exerciseId: String?
    let figure: String
}

/// A workout with nothing in it yet.
struct EmptyStage: View {
    let usual: [UsualExercise]
    let onPick: (UsualExercise) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("What’s first?").plateFont(.footFigure)
                Text(usual.isEmpty ? "No plan today. Find the exercise you want to start with." : "No plan today. These are the ones you do most.")
                    .plateFont(.body)
                    .foregroundStyle(.inkSecondary)
            }
            PlateGrid {
                ForEach(usual) { exercise in
                    Button { onPick(exercise) } label: {
                        VStack(alignment: .leading, spacing: Spacing.xs) {
                            ExerciseArt(imageName: Constants.exerciseImageName(for: exercise.model), focus: MuscleFocus(exercise.model))
                                .frame(width: 72, height: 72)
                            Spacer(minLength: 0)
                            Text(verbatim: exercise.model.name).plateFont(.plateTitle).plateLines(2)
                            if let last = exercise.last {
                                Text("last \(last)").plateFont(.detailStrong).foregroundStyle(.inkSecondary).plateLines(1).minimumScaleFactor(0.7)
                            }
                        }
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                        .padding(PlateMetrics.padding)
                        .plateSurface()
                    }
                    .buttonStyle(.platePress)
                    .accessibilityElement(children: .combine)
                    .accessibilityHint("Starts the workout with it")
                }
            }
        }
        .foregroundStyle(.inkPrimary)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#Preview("Holding") {
    HoldStage(startedAt: .now.addingTimeInterval(-34), aim: 45, lastTime: 40)
        .background { HoldFill(startedAt: .now.addingTimeInterval(-34), aim: 45) }
        .background(Color.canvas)
}

#Preview("Paused") {
    PausedStage(clock: "24:30").background(Color.canvas)
}

#Preview("All done") {
    ScrollView {
        AllDoneStage(sets: 15, minutes: 41, exercises: [
            DoneExercise(id: "a", name: "T-Bar Row", imageName: nil, figure: "60 kg × 11"),
            DoneExercise(id: "b", name: "Lat Pulldown", imageName: nil, figure: "55 kg × 10")
        ], onExercise: { _ in })
        .padding()
    }
    .background(Color.canvas)
}

#Preview("Nothing yet") {
    ScrollView { EmptyStage(usual: [UsualExercise(model: .mock, last: "80 kg × 8")], onPick: { _ in }).padding() }
        .background(Color.canvas)
}
