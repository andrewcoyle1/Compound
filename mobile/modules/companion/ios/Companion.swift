import Foundation

/// The Live Activity's owner. ActivityKit finds an activity by its attributes' type, and the system reads
/// App Intents from the app itself, so both are compiled there (targets/app) and reached through this.
@MainActor
public protocol WorkoutActivityHosting: AnyObject {
  var isAvailable: Bool { get }
  /// Starts the workout's activity, or updates it. An alert announces the end of a rest. Answers whether it is showing.
  func show(sessionId: String, workoutName: String, state: Data, alert: (title: String, body: String)?) async -> Bool
  /// With a summary, a finished workout's activity stays a while showing it.
  func end(summary: Data?) async
}

public enum CompanionError: LocalizedError {
  /// JavaScript said no, in words for the user.
  case refused(String)
  /// Nobody is signed in, or the app didn't start in time.
  case notReady

  public var errorDescription: String? {
    switch self {
    case let .refused(sentence): return sentence
    case .notReady: return String(localized: "Open Compound and sign in first.")
    }
  }
}

/// Questions from outside the app, a button on the Live Activity or Siri, for JavaScript to answer.
///
/// One can launch the app, and then comes before JavaScript is listening for it, so it waits a little.
@MainActor
public final class Companion {
  public static let shared = Companion()

  /// How long a question waits for JavaScript to listen, and then for its answer.
  private static let patience: UInt64 = 10_000_000_000

  /// The app's own host, by the name it has in Objective-C.
  private(set) lazy var activity: (any WorkoutActivityHosting)? =
    (NSClassFromString("CompoundWorkoutActivityHost") as? NSObject.Type)?.init() as? any WorkoutActivityHosting

  var send: ((_ id: String, _ name: String, _ arguments: String) -> Void)?
  private var answered: Set<String> = []
  private var waiting: [(name: String, waiter: CheckedContinuation<Void, Never>)] = []
  private var asked: [String: CheckedContinuation<String?, any Error>] = [:]

  private init() {}

  /// Asks JavaScript, and answers what it answers: a JSON object, or nothing.
  public func ask(_ name: String, _ arguments: [String: Any] = [:]) async throws -> [String: Any] {
    await listening(for: name)
    guard answered.contains(name), let send else { throw CompanionError.notReady }
    let id = UUID().uuidString
    let json = (try? JSONSerialization.data(withJSONObject: arguments)).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
    let answer: String? = try await withCheckedThrowingContinuation { continuation in
      asked[id] = continuation
      send(id, name, json)
      Task {
        try? await Task.sleep(nanoseconds: Self.patience)
        asked.removeValue(forKey: id)?.resume(throwing: CompanionError.notReady)
      }
    }
    guard let answer, let object = try? JSONSerialization.jsonObject(with: Data(answer.utf8)) else { return [:] }
    return object as? [String: Any] ?? [:]
  }

  private func listening(for name: String) async {
    guard !answered.contains(name) else { return }
    await withCheckedContinuation { waiter in
      waiting.append((name, waiter))
      Task {
        try? await Task.sleep(nanoseconds: Self.patience)
        release { $0 == name }
      }
    }
  }

  private func release(where isDone: (String) -> Bool) {
    let done = waiting.filter { isDone($0.name) }
    waiting.removeAll { isDone($0.name) }
    done.forEach { $0.waiter.resume() }
  }

  /// The questions JavaScript answers now.
  func answers(_ names: [String]) {
    answered = Set(names)
    release { answered.contains($0) }
  }

  func answer(_ id: String, _ json: String?, refusal: String?) {
    let continuation = asked.removeValue(forKey: id)
    if let refusal {
      continuation?.resume(throwing: refusal.isEmpty ? CompanionError.notReady : CompanionError.refused(refusal))
    } else {
      continuation?.resume(returning: json)
    }
  }
}
