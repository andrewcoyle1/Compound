//
//  WorkoutSessionFixTests.swift
//  CompoundUnitTests
//

import SwiftUI
import Testing
@testable import Compound

/// Tapping a number in a finished workout: nothing is saved until Save, and Put It Back undoes it.
@MainActor
struct WorkoutSessionFixTests {

    /// The session as the screen holds it.
    @MainActor
    private final class Box {
        var session: WorkoutSessionModel
        init(_ session: WorkoutSessionModel) { self.session = session }
        var binding: Binding<WorkoutSessionModel> { Binding(get: { self.session }, set: { self.session = $0 }) }
    }

    private let start = Date(timeIntervalSince1970: 1_766_000_000)

    private var workout: WorkoutSessionModel {
        let sets = [8, 7].enumerated().map { index, reps in
            WorkoutSetModel(
                id: "set-\(index)", authorId: "author-1", index: index + 1, reps: reps, weightKg: 80, isWarmup: false,
                completedAt: start.addingTimeInterval(Double(index + 1) * 300), dateCreated: start
            )
        }
        return WorkoutSessionModel(
            id: "s", authorId: "author-1", name: "Push", dateCreated: start, endedAt: start.addingTimeInterval(1_800),
            exercises: [
                WorkoutExerciseModel(
                    id: "e", authorId: "author-1", templateId: "bench", name: "Bench Press", trackingMode: .weightReps, index: 1, sets: sets
                )
            ]
        )
    }

    private func screen() -> (presenter: WorkoutSessionDetailPresenter, interactor: WorkoutSessionDetailPresenterTests.Interactor) {
        let interactor = WorkoutSessionDetailPresenterTests.Interactor()
        let presenter = WorkoutSessionDetailPresenter(interactor: interactor, router: WorkoutSessionDetailPresenterTests.Router())
        return (presenter, interactor)
    }

    @Test("Test A Tapped Number Saves Only With Save")
    func testATappedNumberSavesOnlyWithSave() async {
        let (presenter, interactor) = screen()
        let box = Box(workout)
        interactor.storedSessions = [workout]

        presenter.onSetPressed(workout.exercises[0].sets[0], in: "e")
        presenter.setFigure(.reps, to: 6, in: box.session)
        #expect(box.session == workout)
        #expect(presenter.change(from: box.session, to: presenter.preview(of: box.session)) == "was 1,200, 160 less")

        presenter.onSaveDraftPressed(session: box.binding)

        #expect(await TestManagers.eventually { interactor.savedSessions.count == 1 })
        #expect(box.session.exercises[0].sets.map(\.reps) == [6, 7])
        #expect(presenter.fixing.sheet == nil)
        #expect(presenter.fixing.done?.setId == "set-0")
    }

    /// The copy on screen can be older than the one stored: a like may have come in.
    @Test("Test A Fix Is Made To The Newest Copy And Put Back On It")
    func testAFixIsMadeToTheNewestCopyAndPutBackOnIt() async {
        let (presenter, interactor) = screen()
        let box = Box(workout)
        var newer = workout
        newer.likedByUserIds = ["friend"]
        interactor.storedSessions = [newer]

        presenter.onNotePressed()
        presenter.onSaveNotePressed(" Shoulder felt fine ", session: box.binding)
        #expect(await TestManagers.eventually { interactor.savedSessions.count == 1 })
        #expect(interactor.savedSessions.first?.notes == "Shoulder felt fine")
        #expect(interactor.savedSessions.first?.likedByUserIds == ["friend"])

        presenter.onPutBackPressed(session: box.binding)
        #expect(await TestManagers.eventually { interactor.savedSessions.count == 2 })
        #expect(interactor.savedSessions.last?.notes == nil)
        #expect(interactor.savedSessions.last?.likedByUserIds == ["friend"])
        #expect(presenter.fixing.done == nil)
    }

    @Test("Who sees it changes at once, and goes back when it can't be saved")
    func whoSeesIt() async {
        let (presenter, interactor) = screen()
        let box = Box(workout)
        interactor.storedSessions = [workout]
        presenter.onSaveWhoSeesPressed(isKept: true, session: box.binding)
        #expect(box.session.isKeptPrivate == true)
        #expect(await TestManagers.eventually { interactor.keptPrivate == [true] })

        interactor.storedSessions = [box.session]
        interactor.keptPrivateError = URLError(.notConnectedToInternet)
        presenter.onSaveWhoSeesPressed(isKept: false, session: box.binding)
        #expect(box.session.isKeptPrivate == nil)
        #expect(await TestManagers.eventually { box.session.isKeptPrivate == true })
    }

    @Test("Test A Slip Is Asked About Once")
    func testASlipIsAskedAboutOnce() async {
        let (presenter, interactor) = screen()
        let box = Box(workout)
        interactor.storedSessions = [workout, WorkoutSessionModel(
            id: "other", authorId: "author-1", name: "Push", dateCreated: start, endedAt: start.addingTimeInterval(60), exercises: workout.exercises
        )]

        presenter.onSetPressed(workout.exercises[0].sets[0], in: "e")
        presenter.setFigure(.weight, to: 800, in: box.session)
        presenter.onSaveDraftPressed(session: box.binding)

        #expect(presenter.fixing.isAskingAboutSlip)
        #expect(presenter.slipWeight(in: box.session) == 80)
        #expect(interactor.savedSessions.isEmpty)

        presenter.onSaveDraftPressed(session: box.binding)
        #expect(await TestManagers.eventually { interactor.savedSessions.count == 1 })
        #expect(box.session.exercises[0].sets[0].weightKg == 800)
    }

    @Test("Test A Failed Save Puts The Old Workout Back On Screen")
    func testAFailedSavePutsTheOldWorkoutBackOnScreen() async {
        let (presenter, interactor) = screen()
        let box = Box(workout)
        interactor.saveError = URLError(.cannotWriteToFile)

        presenter.onSetPressed(workout.exercises[0].sets[1], in: "e")
        presenter.onRemoveSetPressed(session: box.binding)

        #expect(await TestManagers.eventually { box.session == self.workout })
        #expect(presenter.fixing.done == nil)
    }

    @Test("Test Nobody Fixes Someone Else’s Workout")
    func testNobodyFixesSomeoneElsesWorkout() async {
        let (presenter, interactor) = screen()
        interactor.currentUser = UserModel(userId: "reader")
        let box = Box(workout)

        presenter.onSetPressed(workout.exercises[0].sets[0], in: "e")
        presenter.setFigure(.reps, to: 6, in: box.session)
        presenter.onSaveDraftPressed(session: box.binding)

        for _ in 0..<10 { await Task.yield() }
        #expect(box.session == workout)
        #expect(interactor.savedSessions.isEmpty)
    }

    @Test("Test Doing It Again Starts The Same Exercises")
    func testDoingItAgainStartsTheSameExercises() async {
        let (presenter, interactor) = screen()
        let own = WorkoutTemplateModel.mock
        interactor.allWorkoutTemplates = [own]
        var session = workout
        session = WorkoutSessionModel(
            id: "s", authorId: "author-1", name: "Push", workoutTemplateId: own.id, dateCreated: start, exercises: session.exercises
        )

        presenter.onDoItAgainPressed(session: session)

        #expect(await TestManagers.eventually { interactor.startedTemplates.map(\.id) == [own.id] })
    }

    // MARK: - What else it changes

    @Test("Test A Fix Says What It Does To Next Time")
    func testNextWeight() async {
        let (presenter, interactor) = screen()
        interactor.nextWeights = [8: 82.5, 6: 80, 7: 82.5]
        presenter.onSetPressed(workout.exercises[0].sets[0], in: "e")
        await presenter.readNextWeight(in: workout)
        #expect(presenter.nextText(in: workout) == nil)

        presenter.setFigure(.reps, to: 6, in: workout)
        await presenter.readNextWeight(in: workout)
        #expect(presenter.nextText(in: workout) == "Next time: 80 kg, was 82.5 kg")

        // The same next time isn't news.
        presenter.setFigure(.reps, to: 7, in: workout)
        await presenter.readNextWeight(in: workout)
        #expect(presenter.nextText(in: workout) == nil)
    }

    @Test("Test Moving It To Another Week Says What Both Come To")
    func testWeekMove() throws {
        let (presenter, interactor) = screen()
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let other = WorkoutSessionModel(
            id: "other", authorId: "author-1", name: "Pull", dateCreated: start.addingTimeInterval(-7 * 86_400),
            endedAt: start.addingTimeInterval(-7 * 86_400 + 60), exercises: []
        )
        interactor.storedSessions = [workout, other]
        #expect(presenter.weekMove(of: workout, to: start.addingTimeInterval(-3_600), now: start, calendar: calendar) == nil)
        let move = try #require(presenter.weekMove(of: workout, to: start.addingTimeInterval(-7 * 86_400 - 60), now: start, calendar: calendar))
        #expect(move.joinedCount == 2)
        #expect(move.leftCount == 0)
        #expect(move.isToLastWeek)
    }
}
