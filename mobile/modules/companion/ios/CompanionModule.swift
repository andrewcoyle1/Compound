import ExpoModulesCore
import UIKit
import WidgetKit

public class CompanionModule: Module {
  public func definition() -> ModuleDefinition {
    Name("CompoundCompanion")

    Events("onAsk")

    OnCreate {
      Task { @MainActor [weak self] in
        Companion.shared.send = { id, name, arguments in
          self?.sendEvent("onAsk", ["id": id, "name": name, "arguments": arguments])
        }
      }
    }

    AsyncFunction("answers") { @MainActor (names: [String]) async in
      Companion.shared.answers(names)
    }

    AsyncFunction("answer") { @MainActor (id: String, json: String?, refusal: String?) async in
      Companion.shared.answer(id, json, refusal: refusal)
    }

    AsyncFunction("showActivity") { @MainActor (sessionId: String, workoutName: String, state: String, title: String?, body: String?) async -> Bool in
      guard let activity = Companion.shared.activity, activity.isAvailable else { return false }
      let alert = title.map { (title: $0, body: body ?? "") }
      return await activity.show(sessionId: sessionId, workoutName: workoutName, state: Data(state.utf8), alert: alert)
    }

    AsyncFunction("endActivity") { @MainActor (summary: String?) async in
      await Companion.shared.activity?.end(summary: summary.map { Data($0.utf8) })
    }

    // With nothing to show, the widgets go back to how they were before anyone signed in.
    AsyncFunction("writeWidgets") { (snapshot: String?) in
      WidgetStore.write(snapshot)
    }

    // Before the first screen reads what is kept, so not async.
    Function("leftBehind") { () -> [String: Any] in
      LeftBehind.read()
    }

    AsyncFunction("setQuickActions") { @MainActor (actions: [QuickAction]) async in
      UIApplication.shared.shortcutItems = actions.map { action in
        UIApplicationShortcutItem(
          type: action.type,
          localizedTitle: action.title,
          localizedSubtitle: nil,
          icon: UIApplicationShortcutIcon(systemImageName: action.symbol)
        )
      }
    }
  }
}

/// One of the actions a long press on the app's icon offers.
struct QuickAction: Record {
  @Field var type = ""
  @Field var title = ""
  @Field var symbol = ""
}

/// What the Flutter app, which had this bundle id before, kept on the device (src/services/olderApp.ts).
private enum LeftBehind {
  static func read() -> [String: Any] {
    let kept = Bundle.main.bundleIdentifier.flatMap { UserDefaults.standard.persistentDomain(forName: $0) } ?? [:]
    // Text, numbers and flags are all it kept. JSON takes no dates or data.
    let preferences = kept.filter { $0.value is String || JSONSerialization.isValidJSONObject([$0.value]) }
    let json = try? JSONSerialization.data(withJSONObject: preferences)
    let support = URL.applicationSupportDirectory
    let strava = support.appending(path: "strava")
    let files = (try? FileManager.default.contentsOfDirectory(atPath: strava.path)) ?? []
    var left: [String: Any] = [
      "preferences": json.map { String(decoding: $0, as: UTF8.self) } ?? "{}",
      "strava": Dictionary(uniqueKeysWithValues: files.compactMap { name in text(at: strava.appending(path: name)).map { (name, $0) } }),
    ]
    left["workout"] = text(at: support.appending(path: "active_workout_session.json"))
    return left
  }

  private static func text(at url: URL) -> String? {
    try? String(contentsOf: url, encoding: .utf8)
  }
}

/// The snapshot the widgets read (`WidgetSnapshotStore` in targets/widgets/_shared).
private enum WidgetStore {
  static let key = "widget.snapshot.v1"

  static func write(_ snapshot: String?) {
    guard let group = Bundle.main.object(forInfoDictionaryKey: "AppGroupIdentifier") as? String,
          let defaults = UserDefaults(suiteName: group) else { return }
    let before = defaults.data(forKey: key)
    guard let snapshot else {
      guard before != nil else { return }
      defaults.removeObject(forKey: key)
      return WidgetCenter.shared.reloadAllTimelines()
    }
    let after = Data(snapshot.utf8)
    defaults.set(after, forKey: key)
    if shown(before) != shown(after) { WidgetCenter.shared.reloadAllTimelines() }
  }

  /// All but when it was written: iOS allows a widget only so many reloads a day.
  private static func shown(_ data: Data?) -> NSDictionary? {
    guard let data, var fields = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
    fields.removeValue(forKey: "updatedAt")
    return fields as NSDictionary
  }
}
