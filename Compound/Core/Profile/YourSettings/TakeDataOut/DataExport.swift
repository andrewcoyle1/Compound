//
//  DataExport.swift
//  Compound
//
//  What a person logged, as tables: a row to a set, to a food, to a weigh-in, to a set in a plan and to a
//  day's targets. Weights and lengths are in their own units.
//

import Foundation

struct DataExport: Sendable {

    enum Part: String, CaseIterable, Identifiable, Sendable {
        case workouts, meals, body, plans, targets

        var id: String { rawValue }

        /// The tile's title and the file's name.
        var title: String {
            switch self {
            case .workouts: String(localized: "Workouts")
            case .meals: String(localized: "Meals")
            case .body: String(localized: "Body")
            case .plans: String(localized: "Plans")
            case .targets: String(localized: "Targets")
            }
        }

        var detail: String {
            switch self {
            case .workouts: String(localized: "every set")
            case .meals: String(localized: "every food")
            case .body: String(localized: "weight and tape")
            case .plans: String(localized: "every set in them")
            case .targets: String(localized: "for each day")
            }
        }

        var symbol: String {
            switch self {
            case .workouts: Symbol.workout
            case .meals: Symbol.meal
            case .body: Symbol.scaleWeight
            case .plans: Symbol.macrocycle
            case .targets: Symbol.goal
            }
        }
    }

    var sessions: [WorkoutSessionModel] = []
    var meals: [MealLogModel] = []
    var measurements: [BodyMeasurementEntry] = []
    var plans: [Mesocycle] = []
    /// Workouts of the person's own that are in no plan.
    var workouts: [WorkoutTemplateModel] = []
    var dietPlan: DietPlan?
    var weightUnit: ExerciseWeightUnit = .kilograms
    var lengthUnit: LengthUnitPreference = .centimeters

    /// Only the ones with something in them.
    var files: [SpreadsheetFile] {
        Part.allCases.map(file).filter { !$0.rows.isEmpty }
    }

    func file(_ part: Part) -> SpreadsheetFile {
        switch part {
        case .workouts: workoutsFile
        case .meals: mealsFile
        case .body: bodyFile
        case .plans: plansFile
        case .targets: targetsFile
        }
    }

    private func weight(_ kilograms: Double?) -> SpreadsheetFile.Cell {
        .number(kilograms.map { UnitConversion.convertWeight($0, to: weightUnit) })
    }

    private var weightTitle: String { "\(String(localized: "Weight")) (\(weightUnit.abbreviation))" }

    // MARK: - Workouts

    private var workoutsFile: SpreadsheetFile {
        let rows = sessions.filter(\.isFinishedWorkout).sorted { $0.dateCreated < $1.dateCreated }.flatMap { session in
            session.exercises.flatMap { exercise in
                exercise.sets.filter { $0.completedAt != nil }.map { row($0, of: exercise, in: session) }
            }
        }
        return SpreadsheetFile(
            name: Part.workouts.title,
            header: [
                String(localized: "Date"), String(localized: "Time"), String(localized: "Workout"), String(localized: "Exercise"),
                String(localized: "Set"), String(localized: "Kind"), String(localized: "Side"), String(localized: "Reps"),
                weightTitle, String(localized: "Level"), String(localized: "Seconds"), String(localized: "Meters"),
                String(localized: "Effort (RPE)"), String(localized: "Notes")
            ],
            rows: rows
        )
    }

    private func row(_ set: WorkoutSetModel, of exercise: WorkoutExerciseModel, in session: WorkoutSessionModel) -> [SpreadsheetFile.Cell] {
        [
            .day(session.dateCreated), .time(set.completedAt ?? session.dateCreated), .text(session.name), .text(exercise.name),
            .whole(set.index), .text(set.isWarmup ? String(localized: "Warm-up") : set.kind.displayName), .text(set.side?.name),
            .whole(set.reps), weight(set.weightKg), .whole(set.level), .whole(set.durationSec), .number(set.distanceMeters),
            .number(set.rpe), .text(exercise.notes)
        ]
    }

    // MARK: - Meals

    private var mealsFile: SpreadsheetFile {
        // A column for each nutrient that any food says something about.
        let keys = NutrientKey.allCases.filter { key in meals.contains { $0.items.contains { $0.nutrients[key] != nil } } }
        let rows = meals.sorted { $0.date < $1.date }.flatMap { meal in
            meal.items.map { item -> [SpreadsheetFile.Cell] in
                let start: [SpreadsheetFile.Cell] = [
                    .text(meal.dayKey), .time(meal.date), .text(item.displayName), .number(item.amount), .text(item.unit)
                ]
                return start + keys.map { .number(item.nutrients[$0]) } + [.text(meal.notes)]
            }
        }
        let start = [
            String(localized: "Date"), String(localized: "Time"), String(localized: "Food"), String(localized: "Amount"), String(localized: "Unit")
        ]
        return SpreadsheetFile(
            name: Part.meals.title,
            header: start + keys.map { "\($0.name) (\($0.unit))" } + [String(localized: "Notes")],
            rows: rows
        )
    }

    // MARK: - Body

    private var bodyFile: SpreadsheetFile {
        let entries = measurements.filter { $0.deletedAt == nil }.sorted { $0.date < $1.date }
        let kinds = BodyMeasurementKind.allCases.filter { kind in entries.contains { $0[keyPath: kind.entryValue] != nil } }
        let length = lengthUnit == .inches ? "in" : "cm"
        let rows = entries.map { entry -> [SpreadsheetFile.Cell] in
            let start: [SpreadsheetFile.Cell] = [.day(entry.date), .time(entry.date), weight(entry.weightKg), .number(entry.bodyFatPercentage)]
            let tape = kinds.map { kind -> SpreadsheetFile.Cell in
                .number(entry[keyPath: kind.entryValue].map { UnitConversion.convertLength($0, to: lengthUnit) })
            }
            return start + tape + [.text(entry.notes)]
        }
        let start = [String(localized: "Date"), String(localized: "Time"), weightTitle, "\(String(localized: "Body Fat")) (%)"]
        return SpreadsheetFile(
            name: Part.body.title,
            header: start + kinds.map { "\($0.displayName) (\(length))" } + [String(localized: "Notes")],
            rows: rows
        )
    }

    // MARK: - Plans

    private var plansFile: SpreadsheetFile {
        let planned = plans.flatMap { plan in plan.workoutTemplates.flatMap { rows($0, plan: plan.name) } }
        return SpreadsheetFile(
            name: Part.plans.title,
            header: [
                String(localized: "Plan"), String(localized: "Workout"), String(localized: "Exercise"), String(localized: "From round"),
                String(localized: "Set"), String(localized: "Kind"), String(localized: "Fewest reps"), String(localized: "Most reps"),
                String(localized: "Reps left"), String(localized: "Rest, seconds"), String(localized: "Notes")
            ],
            rows: planned + workouts.flatMap { rows($0, plan: nil) }
        )
    }

    private func rows(_ workout: WorkoutTemplateModel, plan: String?) -> [[SpreadsheetFile.Cell]] {
        workout.exercises.flatMap { exercise in
            let rounds = [MicrocycleSetTargets(fromMicrocycle: 1, setTargets: exercise.setTargets)]
                + exercise.setTargetsByMicrocycle.sorted { $0.fromMicrocycle < $1.fromMicrocycle }
            return rounds.flatMap { round in
                round.setTargets.map { target -> [SpreadsheetFile.Cell] in
                    [
                        .text(plan), .text(workout.name), .text(exercise.exercise.name), .whole(round.fromMicrocycle),
                        .whole(target.setNumber), .text(SetKind(target.setType).displayName), .whole(target.minReps), .whole(target.maxReps),
                        .whole(target.rirTarget), .whole(exercise.restSeconds), .text(exercise.notes)
                    ]
                }
            }
        }
    }

    // MARK: - Targets

    private var targetsFile: SpreadsheetFile {
        let weeks = (dietPlan?.earlier ?? []).map { rows($0.days, from: $0.startsOn) }
            + (dietPlan.map { [rows($0.days, from: $0.startsOn)] } ?? [])
        return SpreadsheetFile(
            name: Part.targets.title,
            header: [
                String(localized: "From"), String(localized: "Day"), "\(String(localized: "Calories")) (kcal)",
                "\(String(localized: "Protein")) (g)", "\(String(localized: "Carbs")) (g)", "\(String(localized: "Fat")) (g)"
            ],
            rows: weeks.flatMap { $0 }
        )
    }

    /// A plan's days run from Monday.
    private func rows(_ days: [DailyMacroTarget], from start: String?) -> [[SpreadsheetFile.Cell]] {
        let names = Calendar.current.standaloneWeekdaySymbols
        return days.enumerated().map { index, day in
            [
                .text(start), .text(names[(index + 1) % names.count]), .number(day.calories), .number(day.proteinGrams),
                .number(day.carbGrams), .number(day.fatGrams)
            ]
        }
    }
}

// MARK: - On this phone

extension DataExport {

    /// One place, emptied each time: these are somebody's meals and weight.
    static var folder: URL { URL.temporaryDirectory.appending(path: "DataExport", directoryHint: .isDirectory) }

    /// Off the main actor, since years of meals take a while to write.
    @concurrent
    func write(to folder: URL = DataExport.folder) async throws -> [URL] {
        Self.clear(folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return try files.map { file in
            let url = folder.appending(path: file.fileName)
            try file.data().write(to: url, options: [.atomic, .completeFileProtection])
            return url
        }
    }

    static func clear(_ folder: URL = DataExport.folder) {
        try? FileManager.default.removeItem(at: folder)
    }
}
