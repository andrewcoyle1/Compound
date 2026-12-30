//
//  TodaysWorkoutCardPresenter+Stage.swift
//  Compound
//
//  What Today's stage says about the workout.
//

import Foundation

extension TodaysWorkoutCardPresenter {

    /// Today's workout is the one in the tracker now.
    var isUnderWay: Bool {
        guard let template = todaysWorkoutTemplate, let active = interactor.activeSession else { return false }
        return active.workoutTemplateId == template.id
    }

    func onStageStartPressed() {
        if isUnderWay {
            router.showWorkoutTrackerView()
        } else {
            onStartPressed()
        }
    }

    /// "Week 3 of 5", "5 exercises", "~40 min", as many as are known.
    var stageLines: [String] {
        guard let template = todaysWorkoutTemplate else { return [] }
        return [
            weekText,
            String(localized: "\(template.exercises.count) exercises"),
            estimatedDurationText
        ].compactMap { $0 }
    }

    /// The first exercise that has a picture.
    var stageImageName: String? {
        todaysWorkoutTemplate?.exercises.lazy.compactMap { Constants.exerciseImageName(for: $0.exercise) }.first
    }

    /// "Bench Press opens at 102.5 kg × 8."
    var openingText: String? {
        guard let first = opening else { return nil }
        return String(localized: "\(first.exercise) opens at \(first.detail).")
    }

    struct Result: Equatable {
        struct Amount: Identifiable, Equatable {
            let name: String
            let value: String
            var unit: String?
            var id: String { name }
        }

        let figures: [Amount]
        /// "Bench Press, 100 kg × 5. Your best yet."
        let record: String?
        let imageName: String?
    }

    /// What a session came to: its minutes, sets and weight, and its first record. Sets count a left/right
    /// pair once, and weight is in the user's body-weight unit, as the session's own screen shows them.
    func result(of session: WorkoutSessionModel) -> Result {
        let whole = { (value: Double) in value.formatted(.number.precision(.fractionLength(0))) }
        var figures = [
            Result.Amount(name: String(localized: "minutes"), value: whole((session.activeDuration ?? 0) / 60)),
            Result.Amount(name: String(localized: "sets"), value: whole(Double(session.loggedSetCount)))
        ]
        if session.loggedVolumeKg > 0 {
            let unit = interactor.currentUser?.submittedWeightUnitPreference ?? .kilograms
            let lifted = unit == .pounds ? UnitConversion.kgToLbs(session.loggedVolumeKg) : session.loggedVolumeKg
            figures.append(Result.Amount(name: String(localized: "lifted"), value: whole(lifted), unit: unit.abbreviation))
        }
        let record = WorkoutSessionHighlights.personalRecords(in: session, priorSessions: interactor.workoutSessions, limit: 1).first
        return Result(
            figures: figures,
            record: record.map { String(localized: "\($0.exerciseName), \($0.detail). Your best yet.") },
            imageName: session.exercises.lazy.compactMap { exercise in
                exercise.imageName ?? Constants.exerciseImageName(for: exercise.name)
            }.first { !$0.isEmpty }
        )
    }

    func onSessionPressed(_ session: WorkoutSessionModel) {
        interactor.trackEvent(event: Event.completedSessionPressed)
        router.showWorkoutSessionDetailView(delegate: WorkoutSessionDetailDelegate(workoutSession: session))
    }
}
