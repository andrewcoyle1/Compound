import ActivityKit
internal import CompoundCompanion
import Foundation

/// The Live Activity, driven from JavaScript, which works out what it shows. Its buttons
/// (`WorkoutRestTimerIntents.swift`) run in this process and reach JavaScript through this.
@MainActor
@objc(CompoundWorkoutActivityHost)
final class WorkoutActivityHost: NSObject, WorkoutActivityHosting {
  private typealias State = WorkoutActivityAttributes.ContentState

  /// The last state sent, so that a tap which changed nothing can still take the loading state off.
  private var last: State?
  /// The workout whose activity the user swiped away: it stays away until the next workout.
  private var dismissed: String?
  private var watching: Task<Void, Never>?

  override init() {
    super.init()
    LiveActivityIntentHandler.current = self
  }

  var isAvailable: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

  func show(sessionId: String, workoutName: String, state data: Data, alert: (title: String, body: String)?) async -> Bool {
    guard sessionId != dismissed, let state = Self.decoded(data) else { return false }
    last = state
    let showing = Activity<WorkoutActivityAttributes>.activities.first {
      $0.attributes.sessionId == sessionId && ($0.activityState == .active || $0.activityState == .stale)
    }
    if let showing {
      if watching == nil { watch(showing) }
      let configuration = alert.map {
        AlertConfiguration(title: LocalizedStringResource(stringLiteral: $0.title), body: LocalizedStringResource(stringLiteral: $0.body), sound: .default)
      }
      await showing.update(ActivityContent(state: state, staleDate: state.restEndsAt, relevanceScore: 100), alertConfiguration: configuration)
      return true
    }
    // Any other belongs to an earlier workout.
    for other in Activity<WorkoutActivityAttributes>.activities {
      await other.end(nil, dismissalPolicy: .immediate)
    }
    do {
      let started = try Activity.request(
        attributes: WorkoutActivityAttributes(sessionId: sessionId, workoutName: workoutName),
        content: ActivityContent(state: state, staleDate: state.restEndsAt, relevanceScore: 100),
        pushType: nil
      )
      watch(started)
      return true
    } catch {
      return false
    }
  }

  private func watch(_ activity: Activity<WorkoutActivityAttributes>) {
    watching?.cancel()
    watching = Task { [weak self] in
      for await state in activity.activityStateUpdates where state == .dismissed {
        guard !Task.isCancelled else { return }
        self?.dismissed = activity.attributes.sessionId
      }
    }
  }

  func end(summary data: Data?) async {
    watching?.cancel()
    watching = nil
    dismissed = nil
    let summary = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
    for activity in Activity<WorkoutActivityAttributes>.activities {
      var state = last ?? activity.content.state
      state.isActive = false
      state.restEndsAt = nil
      state.isProcessingIntent = false
      state.isWorkoutEnded = true
      if let summary {
        state.finalDurationSeconds = summary["durationSeconds"] as? Double
        state.finalCompletedSetsCount = summary["completedSetsCount"] as? Int
        state.finalVolumeKg = summary["volumeKg"] as? Double
        // The unit most sets were logged in, not the last exercise's.
        if let unit = (summary["weightUnit"] as? String).flatMap(LiveActivityWeightUnit.init(rawValue:)) { state.weightUnit = unit }
      }
      // Half an hour is within what the HIG suggests.
      await activity.end(ActivityContent(state: state, staleDate: nil), dismissalPolicy: summary == nil ? .immediate : .after(.now + 30 * 60))
    }
    last = nil
  }

  /// Hands a tap to JavaScript and waits until it is done, what it shows included. If that changed nothing,
  /// the loading state is still up, and is taken down here.
  private func forward(_ name: String, _ arguments: [String: Any] = [:]) async {
    _ = try? await Companion.shared.ask(name, arguments)
    for activity in Activity<WorkoutActivityAttributes>.activities where activity.content.state.isProcessingIntent {
      var state = last ?? activity.content.state
      state.isProcessingIntent = false
      await activity.update(ActivityContent(state: state, staleDate: state.restEndsAt, relevanceScore: 100))
    }
  }

  private static func decoded(_ data: Data) -> State? {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .secondsSince1970
    return try? decoder.decode(State.self, from: data)
  }
}

extension WorkoutActivityHost: LiveActivityIntentHandling {
  func completeSet(id: String) async { await forward("completeSet", ["setId": id]) }
  func adjustLastSetReps(id: String, delta: Int) async { await forward("correctReps", ["setId": id, "delta": delta]) }
  func adjustRest(by seconds: Int) async { await forward("addRest") }
  func skipRest() async { await forward("skipRest") }
  func completeWorkout() async { await forward("completeWorkout") }
}
