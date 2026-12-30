//
//  DataExportTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

/// The files somebody takes away: every row, in a shape a spreadsheet reads back as it was.
struct DataExportTests {

    private let utc = TimeZone(identifier: "UTC") ?? .gmt
    private let american = Locale(identifier: "en_US")
    private let date = Date(timeIntervalSince1970: 1_798_000_200)

    private func text(_ rows: [[SpreadsheetFile.Cell]], locale: Locale? = nil) -> [String] {
        SpreadsheetFile(name: "x", header: ["a"], rows: rows)
            .text(locale: locale ?? american, timeZone: utc)
            .components(separatedBy: "\r\n")
    }

    @Test("Commas, quotes and new lines in a name are quoted")
    func quoting() {
        #expect(text([[.text("Milk, whole"), .text("6\" roll"), .text(nil)]])[1] == "\"Milk, whole\",\"6\"\" roll\",")
    }

    @Test("Text that starts like a formula can't run")
    func formulas() {
        #expect(text([[.text("=1+1"), .text("@me"), .text("-5 kcal"), .number(-5)]])[1] == "'=1+1,'@me,'-5 kcal,-5")
    }

    @Test("Where a comma is the decimal point, semicolons part the cells")
    func decimalComma() {
        #expect(text([[.number(82.5), .text("Leche, entera")]], locale: Locale(identifier: "es_ES"))[1] == "82,5;Leche, entera")
    }

    @Test("A figure that isn't known is empty, and thousands are never grouped")
    func numbers() {
        #expect(text([[.number(nil), .number(.nan), .number(12_345.678), .whole(0)]])[1] == ",,12345.68,0")
    }

    @Test("Days and times are written the same way everywhere")
    func dates() {
        #expect(text([[.day(date), .time(date)]])[1] == "2026-12-23,04:30")
    }

    private func session(finished: Bool = true) -> WorkoutSessionModel {
        var level = WorkoutSetModel(id: "2", authorId: "me", index: 2, reps: 10, isWarmup: false, completedAt: date, dateCreated: date)
        level.level = 7
        let sets = [
            WorkoutSetModel(id: "1", authorId: "me", index: 1, reps: 8, weightKg: 100, isWarmup: true, completedAt: date, dateCreated: date),
            level,
            WorkoutSetModel(id: "3", authorId: "me", index: 3, reps: 8, weightKg: 100, isWarmup: false, dateCreated: date)
        ]
        let exercise = WorkoutExerciseModel(
            id: "e", authorId: "me", templateId: "t", name: "Leg Press", trackingMode: .weightReps, index: 1, sets: sets
        )
        return WorkoutSessionModel(
            id: "s", authorId: "me", name: "Legs", dateCreated: date, endedAt: finished ? date.addingTimeInterval(60) : nil, exercises: [exercise]
        )
    }

    @Test("Every logged set has a row, in the person's own unit, and one not done has none")
    func workouts() throws {
        let file = DataExport(sessions: [session(), session(finished: false)], weightUnit: .pounds).file(.workouts)
        #expect(file.rows.count == 2)
        #expect(file.rows.allSatisfy { $0.count == file.header.count })
        guard case .number(let pounds?) = file.rows[0][8] else {
            Issue.record("No weight")
            return
        }
        #expect(abs(pounds - 220.46) < 0.01)
        #expect(file.rows[1][8] == .number(nil))
        #expect(file.rows[1][9] == .number(7))
    }

    @Test("A meal has a row to a food, and only the nutrients any of them has")
    func meals() {
        let meal = MealLogModel(authorId: "me", dayKey: "2026-12-23", date: date, items: Array(MealItemModel.mocks.prefix(2)))
        let file = DataExport(meals: [meal]).file(.meals)
        #expect(file.rows.count == 2)
        #expect(file.rows.allSatisfy { $0.count == file.header.count })
        #expect(file.header.count == 5 + 4 + 1)
    }

    @Test("Only what was measured has a column, and a deleted weigh-in is left out")
    func body() {
        let entries = [
            BodyMeasurementEntry(authorId: "me", weightKg: 80, waistCircumference: 85, date: date),
            BodyMeasurementEntry(authorId: "me", weightKg: 81, date: date, deletedAt: date)
        ]
        let file = DataExport(measurements: entries).file(.body)
        #expect(file.rows.count == 1)
        #expect(file.header.count == 4 + 1 + 1)
        #expect(file.rows[0].count == file.header.count)
    }

    @Test("A plan has a row to a set, and the week's targets one to a day")
    func plansAndTargets() {
        let export = DataExport(plans: [.mock], workouts: [.mock], dietPlan: .mock)
        let plans = export.file(.plans)
        #expect(!plans.rows.isEmpty)
        #expect(plans.rows.allSatisfy { $0.count == plans.header.count })
        let targets = export.file(.targets)
        #expect(targets.rows.count == DailyMacroTarget.mocks.count)
        #expect(targets.rows.allSatisfy { $0.count == targets.header.count })
    }

    @Test("The page promises exactly the files that are made, and nothing logged makes none")
    func parts() {
        #expect(DataExport().files.isEmpty)
        #expect(DataExport().parts.isEmpty)
        let export = DataExport(
            sessions: [session()], measurements: [BodyMeasurementEntry(authorId: "me", weightKg: 80, date: date)], dietPlan: .mock
        )
        #expect(export.parts == [.workouts, .body, .targets])
        #expect(export.files.map(\.name) == export.parts.map(\.title))
    }

    @Test("The files are written, opened by Excel as UTF-8, and gone once cleared")
    func writing() async throws {
        let folder = URL.temporaryDirectory.appending(path: "DataExportTests-\(UUID().uuidString)")
        let urls = try await DataExport(sessions: [session()]).write(to: folder)
        #expect(urls.count == 1)
        #expect(try Data(contentsOf: urls[0]).starts(with: [0xEF, 0xBB, 0xBF]))
        DataExport.clear(folder)
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }
}
