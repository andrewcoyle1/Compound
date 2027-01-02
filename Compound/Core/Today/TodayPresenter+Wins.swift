//
//  TodayPresenter+Wins.swift
//  Compound
//
//  The wins Today itself notices: protein or steps reached, and a part of the way to a goal weight. Never calories,
//  and never a day done, which would need calories to be on target.
//

import Foundation

/// A day's target worth a sound. There is no case for calories, on purpose.
enum DayTarget: String, CaseIterable {
    case protein, steps
}

extension TodayPresenter {

    /// Long enough for the meal or the weigh-in that brought it to have had its own sound.
    static let winPause: Duration = .seconds(1)

    // MARK: - Protein and steps

    var reachedTargets: Set<DayTarget> {
        var reached = Set<DayTarget>()
        if !isTrainingOnly, let target = nutritionTarget?.proteinGrams, target > 0, (nutritionTotals?.proteinGrams ?? 0) >= target {
            reached.insert(.protein)
        }
        if stepGoal > 0, stepsToday >= stepGoal { reached.insert(.steps) }
        return reached
    }

    /// Once a day for each, and only while Today is on screen: `.task` ends when it isn't.
    func celebrateTargets(after pause: Duration = winPause) async {
        guard let userId = interactor.userId, !reachedTargets.isEmpty else { return }
        do {
            try await Task.sleep(for: pause)
        } catch {
            return
        }
        let told = WinsTold(defaults: defaults)
        let day = Date().dayKey
        let new = reachedTargets.filter { told.isFirst("target_\($0.rawValue)_\(userId)_\(day)") }
        guard !new.isEmpty else { return }
        newTargets = new
        interactor.celebrate(.targetReached)
    }

    // MARK: - The way to a goal weight

    /// The day it is reached and until it is closed. Never where weight is hidden.
    var goalPart: GoalPart? {
        _ = defaultsRevision
        guard let goal = interactor.currentGoal, !isTrainingOnly, !interactor.analyticsSettings.isWeightHidden else { return nil }
        let told = GoalPartRecord.read(for: goal, in: defaults)
        if let part = goal.part(weighIns: interactor.bodyMeasurements, now: now()), part.rawValue > told?.part ?? 0 { return part }
        guard let told, told.day == now().dayKey, !told.isClosed else { return nil }
        return GoalPart(rawValue: told.part)
    }

    /// "2.1 kg of 8 kg, by your trend weight."
    var goalPartDetail: String {
        guard let covered = interactor.currentGoal?.covered(weighIns: interactor.bodyMeasurements) else { return "" }
        let moved = Format.weight(kg: max(0, covered.kilograms), unit: weightUnit)
        return String(localized: "\(moved) of \(Format.weight(kg: covered.total, unit: weightUnit)), by your trend weight.")
    }

    func onGoalPartShown(_ part: GoalPart, after pause: Duration = winPause) async {
        guard let goal = interactor.currentGoal, GoalPartRecord.read(for: goal, in: defaults)?.part ?? 0 < part.rawValue else { return }
        GoalPartRecord(part: part.rawValue, day: now().dayKey).save(for: goal, in: defaults)
        interactor.trackEvent(eventName: "TodayView_GoalPart_Shown", parameters: nil, type: .analytic)
        try? await Task.sleep(for: pause)
        guard !Task.isCancelled else { return }
        interactor.celebrate(.goalPart)
    }

    func onGoalPartClosed(_ part: GoalPart) {
        guard let goal = interactor.currentGoal else { return }
        GoalPartRecord(part: part.rawValue, day: now().dayKey, isClosed: true).save(for: goal, in: defaults)
        defaultsRevision += 1
    }
}
