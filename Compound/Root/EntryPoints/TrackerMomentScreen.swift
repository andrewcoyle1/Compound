//
//  TrackerMomentScreen.swift
//  Compound
//
//  The active workout as it is at one moment, for screenshots and previews: a workout is started,
//  its sets laid out, and the steps to that moment taken before the screen shows.
//

import SwiftUI

/// Named by the launch argument that opens it, which `scripts/screenshots.sh` finds here.
enum TrackerMoment: String, CaseIterable {
    case set = "STARTSCREEN_TRACKER_SET"
    case resting = "STARTSCREEN_TRACKER_RESTING"
    case record = "STARTSCREEN_TRACKER_RECORD"
    case adjusting = "STARTSCREEN_TRACKER_ADJUSTING"
    case nextExercise = "STARTSCREEN_TRACKER_NEXT_EXERCISE"
    case warmup = "STARTSCREEN_TRACKER_WARMUP"
    case warmupLogged = "STARTSCREEN_TRACKER_WARMUP_LOGGED"
    case nextOpen = "STARTSCREEN_TRACKER_NEXT_OPEN"
    case drop = "STARTSCREEN_TRACKER_DROP"
    case levels = "STARTSCREEN_TRACKER_LEVELS"
    case superset = "STARTSCREEN_TRACKER_SUPERSET"
    case fixing = "STARTSCREEN_TRACKER_FIXING"
    case keypad = "STARTSCREEN_TRACKER_KEYPAD"
    case ready = "STARTSCREEN_TRACKER_READY"
    case holding = "STARTSCREEN_TRACKER_HOLDING"
    case paused = "STARTSCREEN_TRACKER_PAUSED"
    case allDone = "STARTSCREEN_TRACKER_ALL_DONE"
    case empty = "STARTSCREEN_TRACKER_EMPTY"
    case list = "STARTSCREEN_TRACKER_LIST"
    case addSheet = "STARTSCREEN_TRACKER_ADD_SHEET"
    case moreSheet = "STARTSCREEN_TRACKER_MORE_SHEET"
    case finishSheet = "STARTSCREEN_TRACKER_FINISH_SHEET"
    case stillTraining = "STARTSCREEN_TRACKER_STILL_TRAINING"
    case swapSheet = "STARTSCREEN_TRACKER_SWAP_SHEET"
    case moveSheet = "STARTSCREEN_TRACKER_MOVE_SHEET"
    case deleted = "STARTSCREEN_TRACKER_DELETED"
}

struct TrackerMomentScreen: View {
    let builder: CoreBuilder
    let router: AnyRouter
    let moment: TrackerMoment

    @State private var presenter: WorkoutTrackerPresenter?

    var body: some View {
        if let presenter {
            let coreRouter = CoreRouter(router: router, builder: builder)
            WorkoutTrackerView(
                presenter: presenter,
                exerciseActions: ExerciseTrackerPresenter(interactor: builder.interactor, router: coreRouter),
                setActions: SetTrackerRowPresenter(interactor: builder.interactor, router: coreRouter)
            )
        } else {
            ProgressView().task { await start() }
        }
    }

    private func start() async {
        let interactor = builder.interactor
        try? await interactor.startWorkout(for: .mock, in: nil)
        if var session = interactor.activeSession, !session.exercises.isEmpty {
            lay(out: &session)
            try? interactor.updateActiveSession(session)
        }
        guard let tracker = try? WorkoutTrackerPresenter(interactor: interactor, router: CoreRouter(router: router, builder: builder))
        else { return }
        reach(moment, in: tracker)
        presenter = tracker
    }

    // MARK: - The workout

    private func lay(out session: inout WorkoutSessionModel) {
        let authorId = session.authorId
        let now = Date()
        let logged = { (minutes: Double) in now.addingTimeInterval(-minutes * 60) }
        session.exercises[0].sets = [
            WorkoutSetModel(
                id: "w1", authorId: authorId, index: 1, reps: 8, weightKg: 40, isWarmup: true,
                completedAt: moment == .warmup ? nil : logged(9), dateCreated: now
            ),
            WorkoutSetModel(
                id: "s1", authorId: authorId, index: 2, reps: 10, weightKg: 60, isWarmup: false,
                completedAt: moment == .warmup ? nil : logged(5), dateCreated: now
            ),
            WorkoutSetModel(id: "s2", authorId: authorId, index: 3, reps: 10, weightKg: 60, isWarmup: false, dateCreated: now),
            WorkoutSetModel(id: "s3", authorId: authorId, index: 4, reps: 8, weightKg: 62.5, isWarmup: false, dateCreated: now)
        ]
        switch moment {
        case .warmupLogged:
            putTwoWarmupsFirst(in: &session.exercises[0], at: now)
        case .superset where session.exercises.count > 1:
            for index in 0..<2 { session.exercises[index].supersetGroupId = "tracker-moment" }
            session.exercises[1].sets.removeAll { $0.isWarmup }
        case .levels:
            putOnLevels(&session.exercises[0])
        case .drop:
            session.exercises[0].sets.insert(
                WorkoutSetModel(
                    id: "s1d", authorId: authorId, index: 3, reps: 8, weightKg: 45, kind: .drop, parentSetId: "s1",
                    isWarmup: false, dateCreated: now
                ),
                at: 2
            )
        case .ready, .holding:
            session.exercises.insert(
                WorkoutExerciseModel(
                    id: "plank", authorId: authorId, templateId: "plank", name: "Plank", trackingMode: .timeOnly, index: 1,
                    sets: (1...3).map {
                        WorkoutSetModel(id: "p\($0)", authorId: authorId, index: $0, durationSec: 60, isWarmup: false, dateCreated: now)
                    }
                ),
                at: 0
            )
        case .allDone:
            finish(&session, at: logged(1))
        case .empty:
            session.exercises = []
        default:
            break
        }
    }

    /// Two warm-ups and nothing logged: no rest comes between them.
    private func putTwoWarmupsFirst(in exercise: inout WorkoutExerciseModel, at date: Date) {
        for index in exercise.sets.indices { exercise.sets[index].completedAt = nil }
        exercise.sets.insert(
            WorkoutSetModel(id: "w2", authorId: exercise.authorId, index: 2, reps: 5, weightKg: 50, isWarmup: true, dateCreated: date), at: 1
        )
    }

    private func finish(_ session: inout WorkoutSessionModel, at date: Date) {
        for index in session.exercises.indices {
            for set in session.exercises[index].sets.indices where session.exercises[index].sets[set].completedAt == nil {
                session.exercises[index].sets[set].completedAt = date
            }
        }
    }

    private func putOnLevels(_ exercise: inout WorkoutExerciseModel) {
        exercise.levels = 12
        for index in exercise.sets.indices {
            exercise.sets[index].weightKg = nil
            exercise.sets[index].level = index == 0 ? 3 : 7
        }
    }

    // MARK: - The steps

    private func reach(_ moment: TrackerMoment, in tracker: WorkoutTrackerPresenter) {
        switch moment {
        case .resting, .record: rest(after: moment, in: tracker)
        case .adjusting:
            logNext(in: tracker)
            tracker.onNextSetPressed()
        case .warmupLogged: logNext(in: tracker)
        case .nextExercise:
            logNext(in: tracker)
            logNext(in: tracker)
        case .fixing, .moveSheet, .nextOpen: openTile(moment == .nextOpen ? "s2" : "s1", in: tracker)
        case .keypad: tracker.rulers.first.map(tracker.onFigurePressed)
        case .holding: tracker.nextSet.map { tracker.startHold($0.set.id, at: Date().addingTimeInterval(-22)) }
        default: leaveSet(at: moment, in: tracker)
        }
        tracker.stage.sheet = sheet(at: moment)
    }

    private func leaveSet(at moment: TrackerMoment, in tracker: WorkoutTrackerPresenter) {
        switch moment {
        case .paused: tracker.onPauseResumePressed()
        case .list: tracker.onNamePressed()
        case .deleted: tracker.workoutSession.exercises[0].sets.removeLast()
        default: break
        }
    }

    private func openTile(_ id: String, in tracker: WorkoutTrackerPresenter) {
        tracker.tiles.first { $0.id == id }.map(tracker.onTilePressed)
    }

    private func sheet(at moment: TrackerMoment) -> TrackerStage.Sheet? {
        switch moment {
        case .addSheet: .add
        case .moreSheet: .more
        case .finishSheet: .finish
        case .stillTraining: .stillTraining(lastSet: Date().addingTimeInterval(-4_200))
        case .swapSheet: .swap
        case .moveSheet: .move(setId: "s1")
        default: nil
        }
    }

    private func rest(after moment: TrackerMoment, in tracker: WorkoutTrackerPresenter) {
        logNext(in: tracker)
        guard moment == .record else { return }
        tracker.record = tracker.lastLogged.map { SetRecord(setId: $0.set.id, text: "Best yet, up 2.5 kg") }
    }

    private func logNext(in tracker: WorkoutTrackerPresenter) {
        guard let next = tracker.nextLog else { return }
        tracker.logSet(next.setId, in: next.exerciseId)
    }
}

#Preview("Resting") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in TrackerMomentScreen(builder: builder, router: router, moment: .resting) }
}

#Preview("Superset") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in TrackerMomentScreen(builder: builder, router: router, moment: .superset) }
}

#Preview("List") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in TrackerMomentScreen(builder: builder, router: router, moment: .list) }
}
