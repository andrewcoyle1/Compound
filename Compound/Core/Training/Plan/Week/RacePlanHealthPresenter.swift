//
//  RacePlanHealthPresenter.swift
//  Compound
//

import SwiftUI

/// How someone is this week. Saving it changes the week, and never adds to it.
@Observable
@MainActor
final class RacePlanHealthPresenter {

    enum Feeling: CaseIterable {
        case fine, sore, ill, back
    }

    private let interactor: RacePlanInteractor
    private let router: RacePlanRouter
    private let weekId: String

    private(set) var feeling = Feeling.fine
    private(set) var area: SoreArea?
    var pain = 3
    var isWorse = false
    private(set) var illness: PlanIllness?
    var daysOff = 7
    private(set) var isSaving = false

    static let painRange = 1...10
    static let daysOffRange = 1...60

    init(interactor: RacePlanInteractor, router: RacePlanRouter, weekId: String) {
        self.interactor = interactor
        self.router = router
        self.weekId = weekId
        guard let health = interactor.planWeeks.first(where: { $0.id == weekId })?.state.health else { return }
        if let spot = health.sore?.first {
            feeling = .sore
            area = spot.area
            pain = spot.pain
            isWorse = spot.isWorse
        } else if let illness = health.illness {
            feeling = .ill
            self.illness = illness
        } else if let days = health.daysOff {
            feeling = .back
            daysOff = days
        }
    }

    func onViewAppear() {
        interactor.trackScreenEvent(event: AnyLoggableEvent(eventName: "RacePlanHealthView_Appear"))
    }

    func onFeelingPressed(_ picked: Feeling) {
        feeling = picked
        interactor.playHaptic(option: .selection)
    }

    func onAreaPressed(_ picked: SoreArea) {
        area = picked
        interactor.playHaptic(option: .selection)
    }

    func onIllnessPressed(_ picked: PlanIllness) {
        illness = picked
        interactor.playHaptic(option: .selection)
    }

    /// What is still to be picked is never guessed.
    var canSave: Bool {
        guard !isSaving else { return false }
        return switch feeling {
        case .fine, .back: true
        case .sore: area != nil
        case .ill: illness != nil
        }
    }

    func onSavePressed() async {
        guard canSave, let week = interactor.racePlan?.weeks.first(where: { $0.id == weekId }) else { return }
        isSaving = true
        defer { isSaving = false }
        let isSaved = await router.saving("HowYouAre", for: interactor) {
            try await interactor.changePlanWeek(week) { record in
                record.sore = nil
                record.illness = nil
                record.daysOff = nil
                switch feeling {
                case .fine: break
                case .sore: record.sore = area.map { [PlanSoreSpot(area: .known($0), pain: pain, isWorse: isWorse)] }
                case .ill: record.illness = illness.map { .known($0) }
                case .back: record.daysOff = daysOff
                }
            }
        }
        if isSaved { router.dismissEnvironment() }
    }
}
