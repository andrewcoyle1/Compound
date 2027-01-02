//
//  ImportProgramPresenterTests.swift
//  CompoundUnitTests
//
//  The Import Program screen: read a file, list the names the library did not match, map them
//  (from the library or as new exercises), and save in order — exercises, mesocycles, macrocycle.
//

import Testing
import Foundation
import SwiftUI
@testable import Compound

private struct ImportSaveError: Error { }

@MainActor
struct ImportProgramPresenterTests {

    private final class Interactor: SpyGlobalInteractor, ImportProgramInteractor {
        var userId: String? = "user-1"
        var allExercises: [ExerciseModel] = []
        var saveError: Error?
        /// Every save, in order, as "kind:name".
        private(set) var saves: [String] = []
        private(set) var savedExercises: [ExerciseModel] = []
        private(set) var savedMesocycles: [Mesocycle] = []
        private(set) var savedMacrocycles: [Macrocycle] = []

        func saveExerciseModel(exercise: ExerciseModel, image: PlatformImage?) async throws {
            if let saveError { throw saveError }
            saves.append("exercise:\(exercise.name)")
            savedExercises.append(exercise)
        }

        func saveMesocycle(mesocycle: Mesocycle) async throws {
            saves.append("mesocycle:\(mesocycle.name)")
            savedMesocycles.append(mesocycle)
        }

        func saveMacrocycle(_ macrocycle: Macrocycle) async throws {
            saves.append("macrocycle:\(macrocycle.name)")
            savedMacrocycles.append(macrocycle)
        }
    }

    private final class Router: ImportProgramRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var pickerNames: [String] = []
        private(set) var pickerCallbacks: [@MainActor (ExerciseModel) -> Void] = []
        private(set) var dismissals = 0
        private(set) var alertTitles: [String] = []

        func showImportExercisePickerView(name: String, onSelect: @escaping @MainActor (ExerciseModel) -> Void) {
            pickerNames.append(name)
            pickerCallbacks.append(onSelect)
        }

        private(set) var edits: [EditExerciseDelegate] = []
        func showEditExerciseView(delegate: EditExerciseDelegate) { edits.append(delegate) }

        func dismissEnvironment() { dismissals += 1 }
        func showSimpleAlert(title: String, subtitle: String?) { alertTitles.append(title) }
    }

    private struct Screen {
        let presenter: ImportProgramPresenter
        let interactor: Interactor
        let router: Router
    }

    /// The sample program's library without "Row" and "Leg Press", so two names need mapping.
    private func makeScreen(delegate: ImportProgramDelegate = ImportProgramDelegate()) -> Screen {
        let interactor = Interactor()
        interactor.allExercises = ProgramFixtures.library.filter { !["Row", "Leg Press"].contains($0.name) }
        let router = Router()
        return Screen(presenter: ImportProgramPresenter(interactor: interactor, router: router, delegate: delegate), interactor: interactor, router: router)
    }

    private func temporaryFile(_ name: String, _ contents: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString)-\(name)")
        try Data(contents.utf8).write(to: url)
        return url
    }

    @Test("Test Reading A Sheet Lists The Unmatched Names And Summarises It")
    func testParseListsUnmatched() async {
        let screen = makeScreen()

        await screen.presenter.importFile(at: ProgramFixtures.url("sample-program.xlsx"))

        #expect(screen.presenter.errorMessage == nil)
        #expect(screen.presenter.fileName == "sample-program")
        #expect(screen.presenter.reviewNames == ["Row", "Leg Press"])
        #expect(screen.presenter.status(of: "Row") == String(localized: "Not matched"))
        #expect(!screen.presenter.canSave)
        let summary = screen.presenter.summary
        #expect(summary?.blocks == 2)
        #expect(summary?.weeks == 4)
        #expect(summary?.days == 4)
        #expect(summary?.exercises == 17)
        #expect(summary?.techniques.count == 6)
        #expect(summary?.withRest == 16)
        #expect(screen.interactor.trackedEventNames.contains("ImportProgramView_File_Loaded"))
    }

    @Test("Test Mapping One From The Library And Creating One Allows Saving In Order")
    func testMapCreateAndSave() async throws {
        let screen = makeScreen()
        await screen.presenter.importFile(at: ProgramFixtures.url("sample-program.csv"))

        screen.presenter.onChooseFromLibraryPressed(name: "Row")
        #expect(screen.router.pickerNames == ["Row"])
        let barbellRow = ProgramFixtures.exercise("Barbell Row")
        let onSelect = try #require(screen.router.pickerCallbacks.first)
        onSelect(barbellRow)
        #expect(screen.presenter.status(of: "Row") == "Barbell Row")
        #expect(!screen.presenter.canSave)

        screen.presenter.onCreatePressed(name: "Leg Press")
        #expect(screen.presenter.status(of: "Leg Press") == String(localized: "New exercise"))
        #expect(screen.interactor.saves.isEmpty)
        #expect(screen.presenter.canSave)

        await screen.presenter.save()

        #expect(screen.interactor.saves == ["exercise:Leg Press", "mesocycle:Build", "mesocycle:Peak", "macrocycle:Sample Program"])
        let created = try #require(screen.interactor.savedExercises.first)
        #expect(created.authorId == "user-1")
        #expect(created.trackableMetrics == [.weight, .reps])
        #expect(created.muscleGroups.isEmpty)
        let build = try #require(screen.interactor.savedMesocycles.first)
        #expect(build.workoutTemplates[0].exercises[1].exercise.id == barbellRow.id)
        #expect(build.workoutTemplates[1].exercises[0].substituteExerciseIds == ["ex-hack-squat", created.id])
        let macrocycle = try #require(screen.interactor.savedMacrocycles.first)
        #expect(macrocycle.status == .notStarted)
        #expect(macrocycle.mesocycleIds == screen.interactor.savedMesocycles.map(\.id))
        #expect(screen.interactor.playedHaptics.last.map { "\($0)" } == "success")
        #expect(screen.router.dismissals == 1)
    }

    @Test("Test A Created Exercise Done Per Side Is One-Sided")
    func testCreatedPerSide() async throws {
        let screen = makeScreen()
        let csv = "Day,Exercise,Working Sets,Reps\nWeek 1\nLegs,Step Up,3,10 per leg\n"
        await screen.presenter.importFile(at: try temporaryFile("plan.csv", csv))
        screen.presenter.onCreatePressed(name: "Step Up")

        await screen.presenter.save()

        #expect(screen.interactor.savedExercises.first?.laterality == .unilateral)
    }

    @Test("Test A Parse Error Shows Its Row And Leaves Nothing To Save")
    func testParseErrorShowsRow() async throws {
        let screen = makeScreen()
        let csv = "Day,Exercise,Working Sets\nWeek 1\nPush,Squat,3\nWeek 2\nPush,Leg Curl,3\n"

        await screen.presenter.importFile(at: try temporaryFile("plan.csv", csv))

        let message = try #require(screen.presenter.errorMessage)
        #expect(message.contains("5"))
        #expect(message.contains("Week 2"))
        #expect(!screen.presenter.hasFile)
        #expect(!screen.presenter.canSave)
    }

    @Test("Test A Saved Program Is Handed Back As Its Macrocycle After The Dismissal")
    func testSaveHandsBackTheMacrocycle() async throws {
        var imported: [Macrocycle] = []
        let screen = makeScreen(delegate: ImportProgramDelegate(onImported: { imported.append($0) }))
        await screen.presenter.importFile(at: ProgramFixtures.url("sample-program.csv"))
        screen.presenter.onCreatePressed(name: "Row")
        screen.presenter.onCreatePressed(name: "Leg Press")

        await screen.presenter.save()

        #expect(screen.router.dismissals == 1)
        #expect(imported.count == 1)
        #expect(imported.first?.id == screen.interactor.savedMacrocycles.last?.id)
        #expect(imported.first?.status == .notStarted)
        #expect(imported.first?.mesocycleIds == screen.interactor.savedMesocycles.map(\.id))
    }

    @Test("Test An Unmatched Name Offers The Nearest Library Names And One Tap Maps It")
    func testSuggestions() async {
        let screen = makeScreen()
        let angled = ProgramFixtures.exercise("45° Leg Press")
        screen.interactor.allExercises = ProgramFixtures.library.filter { $0.name != "Leg Press" } + [angled]
        await screen.presenter.importFile(at: ProgramFixtures.url("sample-program.csv"))

        let unmatched = screen.presenter.reviewNames
        #expect(!unmatched.contains("Leg Press"))
        guard let name = unmatched.first else { return }
        let suggested = screen.presenter.suggestions(for: name)
        #expect(suggested.count <= 3)
        if let first = suggested.first {
            #expect(screen.presenter.subtitle(for: name).contains(first.name))
            screen.presenter.onSuggestionPressed(name: name, exercise: first)
            #expect(screen.presenter.status(of: name) == first.name)
            #expect(screen.interactor.trackedEventNames.contains { $0.contains("UseSuggestion") })
        }
    }

    @Test("Test A New Exercise Can Be Given Its Equipment And Muscles, And Saves Without Them Too")
    func testEditNew() async throws {
        let screen = makeScreen()
        await screen.presenter.importFile(at: ProgramFixtures.url("sample-program.csv"))
        screen.presenter.onCreatePressed(name: "Row")
        screen.presenter.onCreatePressed(name: "Leg Press")
        #expect(screen.router.edits.isEmpty)
        #expect(screen.presenter.canSave)

        screen.presenter.onNamePressed("Row")
        let edit = try #require(screen.router.edits.first)
        var row = edit.exercise
        row.muscleGroups = [.lats: .primary]
        edit.onSave?(row)
        #expect(screen.presenter.detailsNote(of: "Row") == String(localized: "tap to add its equipment"))
        row.equipmentVariations = [EquipmentVariation(resistanceEquipment: [EquipmentRef(kind: .freeWeight, id: "dumbbell")])]
        edit.onSave?(row)
        #expect(screen.presenter.detailsNote(of: "Row") == Muscles.lats.name)
        #expect(screen.presenter.detailsNote(of: "Leg Press") == String(localized: "tap to add equipment and muscles"))

        await screen.presenter.save()
        #expect(screen.interactor.savedExercises.map(\.muscleGroups) == [[.lats: .primary], [:]])
        let planned = screen.interactor.savedMesocycles.flatMap(\.workoutTemplates).flatMap(\.exercises).map(\.exercise)
        #expect(planned.contains { $0.name == "Row" })
        #expect(planned.filter { $0.name == "Row" }.allSatisfy { $0.muscleGroups == [.lats: .primary] })
    }

    @Test("Test A Failed Save Shows The Error And Keeps The Screen")
    func testSaveFailure() async {
        let screen = makeScreen()
        await screen.presenter.importFile(at: ProgramFixtures.url("sample-program.csv"))
        screen.presenter.onCreatePressed(name: "Row")
        screen.presenter.onCreatePressed(name: "Leg Press")
        screen.interactor.saveError = ImportSaveError()

        await screen.presenter.save()

        #expect(screen.presenter.errorMessage != nil)
        #expect(screen.interactor.savedMesocycles.isEmpty)
        #expect(screen.interactor.playedHaptics.last.map { "\($0)" } == "error")
        #expect(screen.router.dismissals == 0)
    }

    @Test("Test The App's JSON Needs No Mapping And Saves Its Copied Exercise First")
    func testJSON() async {
        let screen = makeScreen()
        screen.interactor.allExercises = ProgramFixtures.library.filter { $0.name != "Calf Raise" }

        await screen.presenter.importFile(at: ProgramFixtures.url("sample-program.json"))
        #expect(screen.presenter.reviewNames.isEmpty)
        #expect(screen.presenter.canSave)

        await screen.presenter.save()

        #expect(screen.interactor.saves == ["exercise:Calf Raise", "mesocycle:Build", "mesocycle:Peak", "macrocycle:sample-program"])
    }

    // MARK: - A guess, and a photo

    @Test("Test A Guess Is Taken Only With A Yes, One Name At A Time")
    func testGuesses() async throws {
        let screen = makeScreen()
        await screen.presenter.importFile(at: ProgramFixtures.url("sample-program.csv"))
        let first = try #require(screen.presenter.asked)
        #expect(first == screen.presenter.reviewNames.first)
        #expect(screen.presenter.mappings.isEmpty)
        screen.presenter.onNamePressed("Leg Press")
        #expect(screen.presenter.asked == "Leg Press")
        screen.presenter.onMainPressed()
        if screen.presenter.guess(for: "Leg Press") == nil {
            #expect(screen.router.pickerNames == ["Leg Press"])
        } else {
            #expect(screen.presenter.mappings["Leg Press"] != nil)
        }
        screen.presenter.onCreatePressed(name: "Leg Press")
        screen.presenter.onCreatePressed(name: "Row")
        #expect(screen.presenter.asked == nil)
        #expect(screen.presenter.days.allSatisfy { $0.matched == $0.total })
    }

    @Test("Test A Photo's Words Go Through The Same Check")
    func testPhoto() async {
        let interactor = Interactor()
        interactor.allExercises = ["Bench Press", "Squat"].map { ProgramFixtures.exercise($0) }
        var reader = PhotoReader()
        reader.rows = { _ in "Push\nBench Press 3 x 8-12\nLegs\nSquat 5x5\nMystery Lift 3x10" }
        let presenter = ImportProgramPresenter(interactor: interactor, router: Router(), delegate: ImportProgramDelegate(isPhoto: true), reader: reader)
        await presenter.readPhoto(PlatformImage())
        #expect(presenter.days.map(\.name) == ["Push", "Legs"])
        #expect(presenter.days.map(\.matched) == [1, 1])
        #expect(presenter.days.map(\.total) == [1, 2])
        #expect(presenter.reviewNames == ["Mystery Lift"])
    }

    @Test("Test A Photo With No Plan In It Says So")
    func testPhotoOfNothing() async {
        var reader = PhotoReader()
        reader.rows = { _ in "Happy birthday" }
        let presenter = ImportProgramPresenter(interactor: Interactor(), router: Router(), reader: reader)
        await presenter.readPhoto(PlatformImage())
        #expect(presenter.errorMessage != nil)
        #expect(!presenter.hasFile)
    }
}

/// A plan written the ways people write one.
struct PlanTextParserTests {

    private func days(_ text: String) throws -> [[String]] {
        try PlanTextParser.parse(text).blocks[0].weeks[0].days.map { day in
            [day.name] + day.rows.map { "\($0.exerciseName) \($0.workingSets)x\(Int($0.reps?.low ?? 0))-\(Int($0.reps?.high ?? 0))" }
        }
    }

    @Test func setsBeforeOrAfterTheName() throws {
        let text = """
        Day 1: Push
        1. Bench Press 3 x 8-12
        3x10 Lateral Raise
        • Dips 3 sets of 8 reps @ BW

        Monday
        Squat 5×5 100kg
        """
        #expect(try days(text) == [
            ["Day 1: Push", "Bench Press 3x8-12", "Lateral Raise 3x10-10", "Dips 3x8-8"], ["Monday", "Squat 5x5-5"]
        ])
    }

    @Test func aNameWithItsSetsBelowAndNoDayAtAll() throws {
        #expect(try days("Bench Press\n3 x 8\nRow\n4 x 10").flatMap { $0.dropFirst() } == ["Bench Press 3x8-8", "Row 4x10-10"])
    }

    @Test func aDateIsNotAnExercise() {
        #expect(throws: ProgramImportError.noExercises) { try PlanTextParser.parse("12 x 2026\nShopping list") }
    }

    @Test func aColumnOfSetsIsReadWithItsNames() {
        let pieces = [
            TextPiece(text: "3x8", frame: CGRect(x: 0.7, y: 0.80, width: 0.1, height: 0.04)),
            TextPiece(text: "Bench Press", frame: CGRect(x: 0.1, y: 0.81, width: 0.3, height: 0.04)),
            TextPiece(text: "Row", frame: CGRect(x: 0.1, y: 0.70, width: 0.3, height: 0.04))
        ]
        #expect(TextPiece.lines(pieces) == ["Bench Press 3x8", "Row"])
    }
}
