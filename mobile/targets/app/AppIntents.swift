//
//  AppIntents.swift
//
//  Siri and Shortcuts, from the Swift app's `Managers/AppIntents/DialedInAppIntents.swift`. Each intent runs
//  in the app and hands straight to JavaScript (src/features/siri/), where the behavior and the wording live.
//

import AppIntents
internal import CompoundCompanion
import Foundation

@MainActor
private func ask(_ question: String, _ arguments: [String: Any] = [:]) async throws -> [String: Any] {
  try await Companion.shared.ask(question, arguments)
}

// MARK: - Entities

struct WorkoutTemplateEntity: AppEntity {
  static let typeDisplayRepresentation: TypeDisplayRepresentation = "Workout"
  static let defaultQuery = WorkoutTemplateQuery()

  let id: String
  let name: String

  var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }

  init(id: String, name: String) {
    self.id = id
    self.name = name
  }

  init?(_ json: Any?) {
    guard let json = json as? [String: Any], let id = json["id"] as? String, let name = json["name"] as? String
    else { return nil }
    self.init(id: id, name: name)
  }
}

struct WorkoutTemplateQuery: EntityStringQuery {
  func entities(for identifiers: [String]) async throws -> [WorkoutTemplateEntity] {
    try await templates().filter { identifiers.contains($0.id) }
  }

  func entities(matching string: String) async throws -> [WorkoutTemplateEntity] {
    try await templates().filter { $0.name.localizedCaseInsensitiveContains(string) }
  }

  func suggestedEntities() async throws -> [WorkoutTemplateEntity] {
    try await templates()
  }

  /// The library, and the active mesocycle's days.
  private func templates() async throws -> [WorkoutTemplateEntity] {
    let answer = try await ask("workouts")
    return (answer["workouts"] as? [Any] ?? []).compactMap { WorkoutTemplateEntity($0) }
  }
}

enum WeightUnitAppEnum: String, AppEnum {
  case kilograms
  case pounds

  static let typeDisplayRepresentation: TypeDisplayRepresentation = "Unit"
  static let caseDisplayRepresentations: [WeightUnitAppEnum: DisplayRepresentation] = [
    .kilograms: "kg",
    .pounds: "lb",
  ]
}

// MARK: - Intents

struct StartWorkoutIntent: AppIntent {
  static let title: LocalizedStringResource = "Start Workout"
  static let description = IntentDescription("Start one of your workouts and open the tracker.")
  static let openAppWhenRun = true

  @Parameter(title: "Workout")
  var workout: WorkoutTemplateEntity

  static var parameterSummary: some ParameterSummary {
    Summary("Start \(\.$workout)")
  }

  func perform() async throws -> some IntentResult & ProvidesDialog {
    let answer = try await ask("startWorkout", ["id": workout.id])
    return .result(dialog: IntentDialog(stringLiteral: answer["sentence"] as? String ?? ""))
  }
}

struct LogWeightIntent: AppIntent {
  static let title: LocalizedStringResource = "Log Weight"
  static let description = IntentDescription("Record today's body weight.")

  @Parameter(title: "Weight")
  var value: Double

  /// Left empty, the unit is the one set in the app.
  @Parameter(title: "Unit")
  var unit: WeightUnitAppEnum?

  static var parameterSummary: some ParameterSummary {
    Summary("Log \(\.$value) \(\.$unit)")
  }

  func perform() async throws -> some IntentResult & ProvidesDialog {
    var arguments: [String: Any] = ["value": value]
    if let unit { arguments["unit"] = unit.rawValue }
    let answer = try await ask("logWeight", arguments)
    return .result(dialog: IntentDialog(stringLiteral: answer["sentence"] as? String ?? ""))
  }
}

struct WorkoutsThisWeekIntent: AppIntent {
  static let title: LocalizedStringResource = "Workouts This Week"
  static let description = IntentDescription("How many workouts you've finished this week.")

  func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog {
    let answer = try await ask("workoutsThisWeek")
    return .result(
      value: answer["count"] as? Int ?? 0,
      dialog: IntentDialog(stringLiteral: answer["sentence"] as? String ?? "")
    )
  }
}

struct NextWorkoutIntent: AppIntent {
  static let title: LocalizedStringResource = "Today's Workout"
  static let description = IntentDescription("The workout your active mesocycle has for today.")

  func perform() async throws -> some IntentResult & ReturnsValue<WorkoutTemplateEntity?> & ProvidesDialog {
    let answer = try await ask("todaysWorkout")
    return .result(
      value: WorkoutTemplateEntity(answer["workout"]),
      dialog: IntentDialog(stringLiteral: answer["sentence"] as? String ?? "")
    )
  }
}

struct BrowseRecipesIntent: AppIntent {
  static let title: LocalizedStringResource = "Recipes"
  static let description = IntentDescription("Open your recipes.")
  static let openAppWhenRun = true

  func perform() async throws -> some IntentResult {
    _ = try await ask("browseRecipes")
    return .result()
  }
}

// MARK: - App Shortcuts

struct CompoundAppShortcuts: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: StartWorkoutIntent(),
      phrases: [
        "Start \(\.$workout) in \(.applicationName)",
        "Start a workout in \(.applicationName)",
        "Start my \(.applicationName) workout",
      ],
      shortTitle: "Start Workout",
      systemImageName: "play.circle.fill"
    )
    AppShortcut(
      intent: LogWeightIntent(),
      phrases: [
        "Log my weight in \(.applicationName)",
        "Log weight in \(.applicationName)",
      ],
      shortTitle: "Log Weight",
      systemImageName: "scalemass"
    )
    AppShortcut(
      intent: WorkoutsThisWeekIntent(),
      phrases: [
        "How many workouts this week in \(.applicationName)",
        "How many times have I trained this week in \(.applicationName)",
      ],
      shortTitle: "Workouts This Week",
      systemImageName: "calendar"
    )
    AppShortcut(
      intent: NextWorkoutIntent(),
      phrases: [
        "What's my workout today in \(.applicationName)",
        "What's my next \(.applicationName) workout",
      ],
      shortTitle: "Today's Workout",
      systemImageName: "figure.strengthtraining.traditional"
    )
    AppShortcut(
      intent: BrowseRecipesIntent(),
      phrases: [
        "Show my recipes in \(.applicationName)",
        "Open recipes in \(.applicationName)",
      ],
      shortTitle: "Recipes",
      systemImageName: "books.vertical"
    )
  }
}
