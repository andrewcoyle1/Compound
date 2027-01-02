//
//  LittleWinTests.swift
//  CompoundUnitTests
//

import AVFoundation
import Testing
@testable import Compound

/// The sounds and taps of each win, the two switches, and what plays only once.
@MainActor
struct LittleWinTests {

    nonisolated private static let wins: [LittleWin] = [
        .setLogged(inARow: 1), .setLogged(inARow: 9), .exerciseDone, .record, .restOver, .workoutFinished, .workoutOnWeek, .weekDone,
        .rackPlate, .challengeFinished, .mealLogged, .targetReached, .weighIn, .goalPart, .cheer
    ]

    @Test("Every Sound Is In The App And Loads", arguments: SoundEffectFile.allCases)
    func sounds(sound: SoundEffectFile) throws {
        let player = try AVAudioPlayer(contentsOf: #require(sound.url))
        #expect(player.duration > 0)
    }

    @Test("Every Win Taps, In Order And No Harder Than The Phone Can", arguments: wins)
    func taps(win: LittleWin) {
        #expect(!win.taps.isEmpty)
        #expect(win.taps.map(\.time) == win.taps.map(\.time).sorted())
        #expect(win.taps.allSatisfy { $0.time >= 0 && $0.strength > 0 && $0.strength <= 1 })
    }

    @Test("Each Set Sounds A Step Higher, Up To The Fourth")
    func setsClimb() {
        #expect((0...6).map { LittleWin.setLogged(inARow: $0).sound } == [.set1, .set1, .set2, .set3, .set4, .set4, .set4])
    }

    @Test("The Switches Start On And Are Kept")
    func switches() {
        let defaults = TestManagers.scratchDefaults("feedback")
        #expect(FeedbackSwitches(keptIn: defaults) == FeedbackSwitches(sounds: true, vibration: true))
        FeedbackSwitches(sounds: false, vibration: true).keep(in: defaults)
        #expect(FeedbackSwitches(keptIn: defaults) == FeedbackSwitches(sounds: false, vibration: true))
    }

    @Test("A Win Told Once Is Not New Again")
    func toldOnce() {
        let told = WinsTold(defaults: TestManagers.scratchDefaults("wins"))
        #expect(told.isFirst("block"))
        #expect(!told.isFirst("block"))
        #expect(told.isFirst("challenge"))
    }

    @Test("A Spinning Plate Leans Less And Less, And Ends Flat And Upright")
    func spin() {
        #expect(SpinningPlate.at(SpinningPlate.length) == SpinningPlate())
        #expect(SpinningPlate.at(-1) == SpinningPlate.at(0))
        let touches = SpinningPlate.touches
        // Flat as each edge touches, and steepest between two touches.
        #expect(touches.dropLast().allSatisfy { abs(SpinningPlate.at($0).lean) < 0.001 })
        let leans = zip(touches, touches.dropFirst()).map { abs(SpinningPlate.at(($0 + $1) / 2).lean) }
        #expect(leans.dropLast() .elementsEqual(leans.dropLast().sorted(by: >)))
    }

    // MARK: - A record during the workout

    private let start = Date(timeIntervalSince1970: 1_000_000)

    private func session(_ id: String, _ sets: [(kilograms: Double, reps: Int)], daysAgo: Double = 0, isRunning: Bool = false) -> WorkoutSessionModel {
        let date = start.addingTimeInterval(-daysAgo * 86_400)
        return WorkoutSessionModel(
            id: id, authorId: "a", name: "Push", dateCreated: date, endedAt: isRunning ? nil : date,
            exercises: [WorkoutExerciseModel(
                id: "\(id)-e", authorId: "a", templateId: "bench", name: "Bench Press", trackingMode: .weightReps, index: 1,
                sets: sets.enumerated().map { offset, set in
                    WorkoutSetModel(
                        id: "\(id)-\(offset)", authorId: "a", index: offset + 1, reps: set.reps, weightKg: set.kilograms,
                        isWarmup: false, completedAt: date, dateCreated: date
                    )
                }
            )]
        )
    }

    private func record(_ sets: [(kilograms: Double, reps: Int)], of place: Int, before: [WorkoutSessionModel]) -> String? {
        let now = session("now", sets, isRunning: true)
        return WorkoutSessionHighlights.record(of: "now-\(place)", in: now.exercises[0], session: now, priorSessions: before)
    }

    @Test("A Set That Beats Every Earlier Workout Is A Record, Once")
    func record() {
        let before = [session("before", [(60, 8)], daysAgo: 7)]
        #expect(record([(62.5, 8)], of: 0, before: before) == "Best yet, up \(Format.weight(kg: 2.5, unit: ExerciseWeightUnit.kilograms))")
        #expect(record([(60, 10)], of: 0, before: before) == "Best yet, 2 more reps")
        #expect(record([(60, 9)], of: 0, before: before) == "Best yet, 1 more rep")
        #expect(record([(60, 8)], of: 0, before: before) == nil)
        // The same again is not a second record, and more is.
        #expect(record([(62.5, 8), (62.5, 8)], of: 1, before: before) == nil)
        #expect(record([(62.5, 8), (65, 8)], of: 1, before: before) != nil)
    }

    @Test("The First Time An Exercise Is Done Has Nothing To Beat")
    func firstTime() {
        #expect(record([(60, 8)], of: 0, before: []) == nil)
    }
}

/// What the tracker marks for each set.
@MainActor
struct WorkoutTrackerWinTests {

    @Test func setsClimbAndTheLastOneFinishesTheExercise() throws {
        let screen = try WorkoutTrackerTypingScreen(weights: [60, 60, 60])
        for id in ["s1", "s2", "s3"] { screen.presenter.logSet(id, in: "e1") }
        #expect(screen.interactor.celebrated == [.setLogged(inARow: 1), .setLogged(inARow: 2), .exerciseDone])
        #expect(screen.presenter.shownRecord == nil)
    }

    @Test func aRecordIsMarkedInPlaceOfTheSet() throws {
        let screen = try WorkoutTrackerTypingScreen(weights: [60, 60])
        var earlier = try #require(screen.interactor.activeSession)
        earlier = WorkoutSessionModel(
            id: "earlier", authorId: "author-1", name: "Push Day", dateCreated: earlier.dateCreated.addingTimeInterval(-86_400),
            endedAt: earlier.dateCreated.addingTimeInterval(-80_000),
            exercises: earlier.exercises.map { exercise in
                var exercise = exercise
                exercise.sets = exercise.sets.map { set in
                    var set = set
                    set.weightKg = 50
                    set.completedAt = earlier.dateCreated.addingTimeInterval(-85_000)
                    return set
                }
                return exercise
            }
        )
        screen.interactor.workoutSessions = [earlier]

        screen.presenter.logSet("s1", in: "e1")
        #expect(screen.interactor.celebrated == [.record])
        #expect(screen.presenter.shownRecord != nil)
        #expect(screen.presenter.isRecordNew)

        // The next one is no better, and takes the words away.
        screen.presenter.logSet("s2", in: "e1")
        #expect(screen.interactor.celebrated == [.record, .exerciseDone])
        #expect(screen.presenter.shownRecord == nil)
    }
}
