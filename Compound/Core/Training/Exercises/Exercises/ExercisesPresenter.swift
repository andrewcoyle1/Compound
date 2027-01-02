//
//  ExercisesPresenter.swift
//  Compound
//
//  Created by Andrew Coyle on 21/10/2025.
//

import SwiftUI

@Observable
@MainActor
class ExercisesPresenter {
    private let interactor: ExercisesInteractor
    private let router: ExercisesRouter

    var area: BodyArea = .all
    var showsFilters = false
    /// Each exercise's estimated one-rep max from the last time it was done, in kilograms, by its id.
    private(set) var maxes: [String: Double] = [:]
    /// When each was last done, by its id.
    private var lastDone: [String: Date] = [:]

    init(
        interactor: ExercisesInteractor,
        router: ExercisesRouter
    ) {
        self.interactor = interactor
        self.router = router
    }

    func onExercisePressed(exercise: ExerciseModel) {
        router.showExerciseModelDetailView(delegate: ExerciseModelDetailDelegate(exerciseModel: exercise))
    }

    func onNewPressed() {
        router.showCreateExerciseView()
    }

    /// How many of their own say nothing about their muscles or equipment.
    var gapCount: Int { interactor.userExercises.count { !$0.gaps.isEmpty } }

    func onGapsPressed() { router.showExerciseGapsView() }

    /// The ones of an area, those done lately first. What a search found keeps its order, the best match first.
    func shown(_ exercises: [ExerciseModel], isSearching: Bool = false) -> [ExerciseModel] {
        let inArea = exercises.filter { area.trains($0) }
        guard !isSearching else { return inArea }
        return inArea.sorted { first, second in
            switch (lastDone[first.id], lastDone[second.id]) {
            case let (one?, two?): return one > two
            case (_?, nil): return true
            case (nil, _?): return false
            case (nil, nil): return first.name.localizedCaseInsensitiveCompare(second.name) == .orderedAscending
            }
        }
    }

    /// "82 kg", or nil for one never done, or done with no weight.
    func estimatedMax(of exercise: ExerciseModel) -> String? {
        maxes[exercise.id].map { kilograms in
            let unit = interactor.getPreference(templateId: exercise.id).weightUnit
            let value = unit == .pounds ? UnitConversion.kgToLbs(kilograms) : kilograms
            return "\(value.formatted(.number.precision(.fractionLength(0)))) \(unit.abbreviation)"
        }
    }

    private func readMaxes() {
        var maxes: [String: Double] = [:]
        var lastDone: [String: Date] = [:]
        for session in interactor.workoutSessions.filter(\.isFinishedWorkout).sorted(by: { $0.dateCreated > $1.dateCreated }) {
            for exercise in session.exercises {
                let sets = exercise.loggedWorkingSets
                guard !sets.isEmpty else { continue }
                if lastDone[exercise.templateId] == nil { lastDone[exercise.templateId] = session.dateCreated }
                guard maxes[exercise.templateId] == nil else { continue }
                maxes[exercise.templateId] = sets.filter { !$0.isSubSet }.compactMap(ExerciseOneRMAggregator.estimated1RM(of:)).max()
            }
        }
        self.maxes = maxes
        self.lastDone = lastDone
    }

    func onViewAppear() {
        readMaxes()
        interactor.trackScreenEvent(event: Event.onAppear)
    }

    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear)
    }

    enum Event: LoggableEvent {
        case onAppear
        case onDisappear

        var eventName: String {
            switch self {
            case .onAppear:     return "ExercisesView_Appear"
            case .onDisappear:  return "ExercisesView_Disappear"
            }
        }

        var parameters: [String: Any]? { nil }

        var type: LogType { .analytic }
    }
}

/// A part of the body an exercise is for.
enum BodyArea: CaseIterable {
    case all, chest, back, legs, shoulders, arms, core

    var name: String {
        switch self {
        case .all: return String(localized: "All")
        case .chest: return String(localized: "Chest")
        case .back: return String(localized: "Back")
        case .legs: return String(localized: "Legs")
        case .shoulders: return String(localized: "Shoulders")
        case .arms: return String(localized: "Arms")
        case .core: return String(localized: "Core")
        }
    }

    private var muscles: Set<Muscles> {
        switch self {
        case .all: return []
        case .chest: return [.chest, .serratus]
        case .back: return [.lats, .upperBack, .lowerBack, .upperTraps]
        case .legs: return [.quads, .hamstrings, .glutes, .calves, .abductors, .adductors, .tibialis]
        case .shoulders: return [.frontDelts, .sideDelts, .rearDelts, .neck]
        case .arms: return [.biceps, .triceps, .forearms]
        case .core: return [.abs, .obliques]
        }
    }

    /// By the muscles it is mainly for, so a bench press is not under Arms.
    func trains(_ exercise: ExerciseModel) -> Bool {
        self == .all || exercise.muscleGroups.contains { $0.value == .primary && muscles.contains($0.key) }
    }
}
