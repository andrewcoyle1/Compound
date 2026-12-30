//
//  FinishedMomentScreen.swift
//  Compound
//
//  A finished workout at one moment of being put right, for screenshots and previews: the same screen on
//  a workout made up here, with one of its sheets open.
//

import SwiftUI

/// Named by the launch argument that opens it, which `scripts/screenshots.sh` finds here.
enum FinishedMoment: String, CaseIterable {
    case home = "STARTSCREEN_FINISHED"
    case set = "STARTSCREEN_FINISHED_SET"
    case slip = "STARTSCREEN_FINISHED_SLIP"
    case fixed = "STARTSCREEN_FINISHED_FIXED"
    case forgotten = "STARTSCREEN_FINISHED_FORGOTTEN"
    case exercise = "STARTSCREEN_FINISHED_EXERCISE"
    case time = "STARTSCREEN_FINISHED_TIME"
    case leftRunning = "STARTSCREEN_FINISHED_LEFT_RUNNING"
    case note = "STARTSCREEN_FINISHED_NOTE"
    case delete = "STARTSCREEN_FINISHED_DELETE"
    case history = "STARTSCREEN_FINISHED_HISTORY"
    case missed = "STARTSCREEN_FINISHED_MISSED"
}

struct FinishedMomentScreen: View {
    let builder: CoreBuilder
    let router: AnyRouter
    let moment: FinishedMoment

    @State private var session: WorkoutSessionModel?

    var body: some View {
        switch moment {
        case .history: builder.workoutHistoryView(router: router)
        case .missed: MissedWorkoutSheet(workouts: Self.usual) { _, _, _ in }
        default:
            if let session {
                FinishedStart(builder: builder, router: router, moment: moment, session: session)
            } else {
                ProgressView().task { session = await finished() }
            }
        }
    }

    /// The reader's own, so it waits for the mock sign-in.
    private func finished() async -> WorkoutSessionModel {
        for _ in 0..<40 where builder.interactor.currentUser == nil {
            try? await Task.sleep(for: .milliseconds(50))
        }
        return Self.sample(authorId: builder.interactor.currentUser?.userId ?? "", isLeftRunning: moment == .leftRunning)
    }

    private static var usual: [WorkoutSessionModel] {
        ["Push Day A", "Pull Day A", "Leg Day A", "Upper Body"].map { name in
            var session = sample(authorId: "", isLeftRunning: false)
            session.name = name
            return WorkoutSessionModel(id: name, authorId: "", name: name, dateCreated: session.dateCreated, exercises: session.exercises)
        }
    }

    /// Four exercises, three sets each, two days ago.
    static func sample(authorId: String, isLeftRunning: Bool) -> WorkoutSessionModel {
        let day = Calendar.current.date(byAdding: .day, value: -2, to: Date()) ?? Date()
        let start = Calendar.current.date(bySettingHour: 18, minute: 5, second: 0, of: day) ?? day
        let figures: [[(Double, Int)]] = [
            [(80, 8), (80, 7), (77.5, 8)], [(50, 10), (50, 9), (50, 9)], [(20, 10), (20, 9), (20, 9)], [(20, 10), (20, 8), (20, 8)]
        ]
        let library = PrebuiltSeedData.exercises.filter {
            WorkoutSessionModel.trackingMode(for: $0) == .weightReps && !$0.isAssisted && !WorkoutSessionModel.isPerSide($0)
        }
        let exercises = zip(library, figures).enumerated().map { place, pair in
            WorkoutExerciseModel(
                id: "exercise-\(place)", authorId: authorId, templateId: pair.0.id, name: pair.0.name, trackingMode: .weightReps,
                index: place + 1, imageName: Constants.exerciseImageName(for: pair.0),
                sets: pair.1.enumerated().map { index, figure in
                    let logged = start.addingTimeInterval(Double(place * 3 + index + 1) * 200)
                    return WorkoutSetModel(
                        id: "set-\(place)-\(index)", authorId: authorId, index: index + 1, reps: figure.1, weightKg: figure.0,
                        isWarmup: false, completedAt: logged, dateCreated: logged
                    )
                },
                equipmentVariations: pair.0.equipmentVariations
            )
        }
        return WorkoutSessionModel(
            id: "finished-sample", authorId: authorId, name: "Push Day A", dateCreated: start,
            endedAt: start.addingTimeInterval(isLeftRunning ? 372 * 60 : 42 * 60), exercises: exercises, likedByUserIds: ["a", "b", "c"]
        )
    }
}

/// The workout's own screen, with the taps that lead to the moment.
private struct FinishedStart: View {
    let builder: CoreBuilder
    let router: AnyRouter
    let moment: FinishedMoment
    let session: WorkoutSessionModel

    @State private var presenter: WorkoutSessionDetailPresenter

    init(builder: CoreBuilder, router: AnyRouter, moment: FinishedMoment, session: WorkoutSessionModel) {
        self.builder = builder
        self.router = router
        self.moment = moment
        self.session = session
        _presenter = State(initialValue: WorkoutSessionDetailPresenter(
            interactor: builder.interactor, router: CoreRouter(router: router, builder: builder)
        ))
    }

    var body: some View {
        WorkoutSessionDetailView(
            presenter: presenter,
            delegate: WorkoutSessionDetailDelegate(workoutSession: moment == .fixed ? fixed : session),
            authorHeader: { builder.authorHeaderView(router: router, delegate: $0) },
            exerciseEditor: { builder.exerciseEditorView(router: router, delegate: $0, isExpanded: $1) }
        )
        .task { lay() }
    }

    /// The first set with two reps fewer.
    private var fixed: WorkoutSessionModel {
        var fixed = session
        guard let exercise = session.exercises.first, var set = exercise.sets.first else { return session }
        set.reps = 6
        WorkoutFix.replacing(set, in: exercise.id, of: &fixed)
        return fixed
    }

    private func lay() {
        guard let exercise = session.exercises.first, let set = exercise.sets.first else { return }
        switch moment {
        case .set:
            presenter.onSetPressed(set, in: exercise.id)
            presenter.setFigure(.reps, to: 6, in: session)
        case .slip:
            presenter.onSetPressed(set, in: exercise.id)
            presenter.setFigure(.weight, to: 800, in: session)
        case .fixed: presenter.fixing.done = WorkoutFixState.Done(before: session, setId: set.id)
        default: open(exercise)
        }
    }

    private func open(_ exercise: WorkoutExerciseModel) {
        switch moment {
        case .forgotten: presenter.onForgottenSetPressed(session: session, exerciseId: exercise.id)
        case .exercise: presenter.onWrongExercisePressed(exercise.id)
        case .time: presenter.onTimePressed()
        case .leftRunning: presenter.onLeftRunningPressed()
        case .note: presenter.onNotePressed()
        case .delete: presenter.onDeleteAsked()
        default: break
        }
    }
}

#Preview("Finished") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in FinishedMomentScreen(builder: builder, router: router, moment: .home) }
}

#Preview("One set") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in FinishedMomentScreen(builder: builder, router: router, moment: .set) }
}
