//
//  WorkoutTrackerWarmupTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

@MainActor
private struct Screen {
    let presenter: WorkoutTrackerPresenter
    let interactor: WorkoutTrackerInteractorDouble

    init(
        lastTime: Bool = true,
        smartWarmups: Bool = true,
        isShort: Bool = false,
        plan: (inout [WorkoutTemplateExercise]) -> Void = { _ in }
    ) throws {
        let template = PushDay.template(plan)
        interactor = WorkoutTrackerInteractorDouble()
        interactor.allExercises = PushDay.all
        interactor.workoutTemplates = [template.id: template]
        interactor.workoutSettings.addSmartWarmUps = smartWarmups
        var session = PushDay.session(from: template, lastTime: lastTime)
        if isShort { session.isShort = true }
        interactor.activeSession = session
        presenter = try WorkoutTrackerPresenter(interactor: interactor, router: WorkoutTrackerRouterDouble())
    }

    func exercise(_ name: String) throws -> WorkoutExerciseModel {
        try #require(presenter.workoutSession.exercises.first { $0.name == name })
    }

    func weights(_ name: String) throws -> [Double] { try exercise(name).warmups.compactMap(\.weightKg) }

    func logAll(_ name: String) throws {
        let exercise = try exercise(name)
        for set in exercise.sets where set.completedAt == nil { presenter.logSet(set.id, in: exercise.id) }
    }
}

/// The app's own warm-ups follow what is really done.
@MainActor
struct WorkoutTrackerWarmupTests {

    @Test("Doing the first press later moves its warm-ups to the next one")
    func doLaterSwapsWhichIsCold() throws {
        let screen = try Screen()
        #expect(try screen.weights("Incline Press") == [45])

        screen.presenter.onDoLaterPressed(try screen.exercise("Bench Press").id)

        #expect(try screen.weights("Incline Press") == [30, 45])
        #expect(try screen.exercise("Bench Press").warmups.map(\.reps) == [5, 3])
        #expect(try screen.weights("Cable Fly").isEmpty)
    }

    @Test("Without the press that warmed it, the next one is cold")
    func deletingTheWarmerMakesItCold() throws {
        let screen = try Screen()
        screen.presenter.deleteExercise(try screen.exercise("Bench Press").id)
        #expect(try screen.weights("Incline Press") == [30, 45])
    }

    @Test("An exercise opened before the others are done is cold")
    func openingEarlyIsCold() throws {
        let screen = try Screen()
        let fly = try screen.exercise("Cable Fly")
        screen.presenter.deleteExercise(try screen.exercise("Bench Press").id)
        screen.presenter.onDoLaterPressed(try screen.exercise("Incline Press").id)
        screen.presenter.onDoLaterPressed(try screen.exercise("Shoulder Press").id)
        #expect(screen.presenter.currentExercise?.id == fly.id)
        #expect(try screen.exercise("Cable Fly").warmups.count == 1)
    }

    @Test("A warm-up somebody changed is theirs")
    func changedWarmupsStay() throws {
        let screen = try Screen()
        var incline = try screen.exercise("Incline Press")
        incline.sets[0].weightKg = 50
        screen.presenter.replaceExercise(incline)

        screen.presenter.onDoLaterPressed(try screen.exercise("Bench Press").id)

        #expect(try screen.weights("Incline Press") == [50])
    }

    @Test("A plan's number, a ten-minute workout and the setting off are left alone")
    func leftAlone() throws {
        for screen in [
            try Screen { $0[1].warmupSetCount = 1 },
            try Screen(isShort: true),
            try Screen(smartWarmups: false)
        ] {
            let before = try screen.weights("Incline Press")
            screen.presenter.onDoLaterPressed(try screen.exercise("Bench Press").id)
            #expect(try screen.weights("Incline Press") == before)
        }
    }

    @Test("The note says what warmed it, until it is started")
    func theNoteSaysWhy() throws {
        let screen = try Screen()
        #expect(screen.presenter.warmNote == nil)
        try screen.logAll("Bench Press")
        screen.presenter.onSkipRestPressed()

        #expect(screen.presenter.currentExercise?.name == "Incline Press")
        #expect(screen.presenter.warmNote == WarmNote(muscles: "chest", exercises: "Bench Press", count: 1))

        let incline = try screen.exercise("Incline Press")
        screen.presenter.logSet(incline.sets[0].id, in: incline.id)
        #expect(screen.presenter.warmNote == nil)
    }

    @Test("A state saved by an older build still loads")
    func olderStateLoads() throws {
        let older: [String: Any] = [
            "sessionId": "session-1", "acknowledgedNoteTemplateIds": [String](),
            "progressionBaseline": [String: Any](), "customRestSeconds": [String: Int]()
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: older, format: .binary, options: 0)
        let state = try PropertyListDecoder().decode(ActiveWorkoutScreenState.self, from: data)
        #expect(state.autoWarmups == nil)
    }
}

/// "+", then Warm-Up.
@MainActor
struct WarmupSheetTests {

    @Test("One of the two that is missing is offered, and goes in by weight")
    func addsTheMissingOneInOrder() throws {
        let screen = try Screen()
        var bench = try screen.exercise("Bench Press")
        let all = bench.warmups.compactMap(\.weightKg)
        bench.sets.remove(at: 1)
        screen.presenter.replaceExercise(bench)

        screen.presenter.onWarmupPressed()
        let rows = try #require(screen.presenter.warmupSheet?.rows)
        #expect(rows.map(\.isAlreadyIn) == [true, false, true])
        #expect(rows.map(\.isPicked) == [false, true, false])

        screen.presenter.onAddWarmupsPressed()
        #expect(try screen.weights("Bench Press") == all)
        #expect(try screen.exercise("Bench Press").sets.map(\.index) == Array(1...6))
        #expect(screen.presenter.stage.warmup == nil)
    }

    @Test("With all of them in, one more between them is offered")
    func offersOneMoreBetween() throws {
        let screen = try Screen()
        screen.presenter.onWarmupPressed()
        let rows = try #require(screen.presenter.warmupSheet?.rows)
        #expect(rows.count == 4)
        #expect(rows.count(where: \.isPicked) == 1)

        screen.presenter.onAddWarmupsPressed()
        let weights = try screen.weights("Bench Press")
        #expect(weights.count == 4)
        #expect(weights == weights.sorted())
        #expect(Set(weights).count == 4)
    }

    @Test("Once warm, only the heaviest is picked")
    func warmPicksTheHeaviest() throws {
        let screen = try Screen()
        try screen.logAll("Bench Press")
        screen.presenter.onSkipRestPressed()
        var incline = try screen.exercise("Incline Press")
        incline.sets.removeAll(where: \.isWarmup)
        screen.presenter.replaceExercise(incline)

        screen.presenter.onWarmupPressed()
        let sheet = try #require(screen.presenter.warmupSheet)
        #expect(sheet.rows.map(\.isPicked) == [false, true])
        #expect(sheet.warmNote?.count == 1)
    }

    @Test("Changing one picks it")
    func changingPicksIt() throws {
        let screen = try Screen()
        screen.presenter.onWarmupPressed()
        let row = try #require(screen.presenter.warmupSheet?.rows.first)
        #expect(!row.isPicked)
        let reps = try #require(row.rulers.first { $0.metric == .reps })

        screen.presenter.onWarmupStepped(row.id, reps, by: 1)

        let changed = try #require(screen.presenter.warmupSheet?.rows.first)
        #expect(changed.isPicked)
        #expect(changed.rulers.first { $0.metric == .reps }?.value == reps.value.map { $0 + 1 })
    }

    @Test("Change opens one warm-up's figures at a time, and closes them again")
    func changeOpensAndCloses() throws {
        let screen = try Screen()
        screen.presenter.onWarmupPressed()
        let ids = try #require(screen.presenter.warmupSheet?.rows.map(\.id))

        screen.presenter.onWarmupChangePressed(ids[0])
        screen.presenter.onWarmupChangePressed(ids[1])
        #expect(screen.presenter.warmupSheet?.rows.filter(\.isOpen).map(\.id) == [ids[1]])

        screen.presenter.onWarmupChangePressed(ids[1])
        #expect(screen.presenter.warmupSheet?.rows.contains(where: \.isOpen) == false)
    }

    @Test("An empty one goes in with nothing in it, its figures open")
    func emptyWarmup() throws {
        let screen = try Screen()
        screen.presenter.onWarmupPressed()
        screen.presenter.onEmptyWarmupPressed()

        let warmups = try screen.exercise("Bench Press").warmups
        #expect(warmups.count == 4)
        #expect(warmups.last?.weightKg == nil)
        #expect(screen.presenter.stage.isAdjusting)
    }

    @Test("With no weight yet, it asks for that first")
    func asksForTheWeight() throws {
        let screen = try Screen(lastTime: false)
        screen.presenter.onWarmupPressed()
        #expect(screen.presenter.warmupSheet?.needsWeight == true)
        #expect(screen.presenter.warmupSheet?.rows.isEmpty == true)

        // Its blank warm-ups come first, so the working set opens as a later one.
        let working = try #require(screen.exercise("Bench Press").workingSets.first)
        screen.presenter.onPickWarmupWeightPressed()
        #expect(screen.presenter.stage.fixing?.draft.id == working.id)
    }

    @Test("With no warm-ups before it, picking the weight opens the next set's own figures")
    func picksTheNextSetsWeight() throws {
        let screen = try Screen(lastTime: false)
        var bench = try screen.exercise("Bench Press")
        bench.sets.removeAll(where: \.isWarmup)
        screen.presenter.replaceExercise(bench)

        screen.presenter.onWarmupPressed()
        screen.presenter.onPickWarmupWeightPressed()
        #expect(screen.presenter.stage.isAdjusting)
    }
}
