//
//  WorkoutHistoryPresenter+Pairs.swift
//  Compound
//
//  Past Workouts asks about two that look like one, and holds what was deleted for thirty days.
//

import Foundation

extension WorkoutHistoryPresenter {

    // MARK: - Two that look like one

    /// The latest one nobody has answered.
    var pair: WorkoutPair? {
        let answered = Set(defaults.stringArray(forKey: Self.apartKey(currentUser?.userId)) ?? [])
        return WorkoutPair.all(in: workoutSessions).first { !answered.contains($0.id) }
    }

    func pairTitle(_ pair: WorkoutPair) -> String {
        pair.kind == .twice ? String(localized: "The Same One Twice?") : String(localized: "One Workout?")
    }

    /// "They overlap by 40 min."
    func pairDetail(_ pair: WorkoutPair) -> String {
        let length = WorkoutSessionDetailPresenter.lengthText
        return pair.kind == .twice
            ? String(localized: "They overlap by \(length(pair.overlap)).")
            : String(localized: "You finished \(pair.first.name), then started again \(length(pair.breakBetween)) later.")
    }

    /// "6:05 – 6:47 PM"
    func span(of session: WorkoutSessionModel) -> String {
        (session.dateCreated..<max(session.dateCreated, session.endedAt ?? session.dateCreated)).formatted(.interval.hour().minute())
    }

    func onPairPressed(_ pair: WorkoutPair) {
        interactor.playHaptic(option: .selection)
        openPair = pair
    }

    /// "They're Two Workouts": never asked about again on this phone.
    func onKeepApartPressed(_ pair: WorkoutPair) {
        interactor.playHaptic(option: .selection)
        let key = Self.apartKey(currentUser?.userId)
        defaults.set((defaults.stringArray(forKey: key) ?? []) + [pair.id], forKey: key)
        openPair = nil
    }

    /// The other one can be put back for thirty days.
    func onKeepOnePressed(_ pair: WorkoutPair, keeping kept: WorkoutSessionModel) async {
        let other = kept.id == pair.first.id ? pair.second : pair.first
        openPair = nil
        await change("KeepOne") {
            try self.deletedStore?.keep(other)
            try await self.interactor.deleteWorkoutSession(id: other.id)
        }
    }

    /// The whole workout is saved before its second part goes, so that no set is ever only in memory.
    func onJoinPressed(_ pair: WorkoutPair) async {
        openPair = nil
        await change("Join") {
            try await self.interactor.saveWorkoutSession(pair.joined)
            try await self.interactor.deleteWorkoutSession(id: pair.second.id)
        }
    }

    private static func apartKey(_ userId: String?) -> String { "workouts_apart_\(userId ?? "")" }

    // MARK: - Putting one back

    private var deletedStore: DeletedWorkouts? {
        currentUser.map { DeletedWorkouts(userId: $0.userId, root: deletedRoot) }
    }

    func refreshDeleted() { deleted = deletedStore?.all() ?? [] }

    func onDeletedPressed() {
        interactor.playHaptic(option: .selection)
        isShowingDeleted = true
    }

    func onPutBackPressed(_ workout: DeletedWorkout) async {
        await change("PutBack") {
            try await self.interactor.saveWorkoutSession(workout.session.putBack)
            self.deletedStore?.remove(id: workout.id)
        }
        if deleted.isEmpty { isShowingDeleted = false }
    }

    /// Saved on this device, and the list read again.
    private func change(_ name: String, _ work: () async throws -> Void) async {
        interactor.trackEvent(eventName: "WorkoutHistoryView_\(name)_Start", parameters: nil, type: .analytic)
        do {
            try await work()
            interactor.trackEvent(eventName: "WorkoutHistoryView_\(name)_Success", parameters: nil, type: .analytic)
            interactor.playHaptic(option: .success)
        } catch {
            interactor.trackEvent(eventName: "WorkoutHistoryView_\(name)_Fail", parameters: error.eventParameters, type: .severe)
            interactor.playHaptic(option: .error)
            router.showSimpleAlert(title: String(localized: "Unable to Save Workout"), subtitle: String(localized: "Please try again."))
        }
        refreshDeleted()
    }
}
