//
//  ExerciseGaps.swift
//  Compound
//
//  What one of the person's own exercises doesn't say yet, and filling it in from the library. An import
//  makes an exercise from a name alone, so its muscles and equipment are often blank.
//

import Foundation

enum ExerciseGap: CaseIterable {
    case equipment, muscles
}

extension Set<ExerciseGap> {
    /// "Add Its Equipment and Muscles"
    var title: String {
        switch (contains(.equipment), contains(.muscles)) {
        case (true, true): return String(localized: "Add Its Equipment and Muscles")
        case (true, false): return String(localized: "Add Its Equipment")
        default: return String(localized: "Say What It Trains")
        }
    }

    /// "no equipment or muscles"
    var summary: String {
        switch (contains(.equipment), contains(.muscles)) {
        case (true, true): return String(localized: "no equipment or muscles")
        case (true, false): return String(localized: "no equipment")
        default: return String(localized: "no muscles")
        }
    }
}

extension ExerciseModel {
    /// Work done with just the body needs no equipment.
    var gaps: Set<ExerciseGap> {
        var gaps: Set<ExerciseGap> = []
        if muscleGroups.isEmpty { gaps.insert(.muscles) }
        if !isBodyweight, !hasEquipment { gaps.insert(.equipment) }
        return gaps
    }

    private var hasEquipment: Bool {
        equipmentVariations.contains { !$0.resistanceEquipment.isEmpty || !$0.supportEquipment.isEmpty }
    }

    /// This with its blanks taken from `other`. Nothing already said changes. The share of the body it moves is
    /// left out, because it would change the figures of sets already logged.
    func filled(from other: ExerciseModel) -> ExerciseModel {
        var new = self
        if muscleGroups.isEmpty { new.muscleGroups = other.muscleGroups }
        if !isBodyweight, !hasEquipment { new.equipmentVariations = other.equipmentVariations }
        if (description ?? "").isEmpty { new.description = other.description }
        new.type = type ?? other.type
        new.laterality = laterality ?? other.laterality
        if rangeOfMotion == 0 { new.rangeOfMotion = other.rangeOfMotion }
        if stability == 0 { new.stability = other.stability }
        return new
    }
}

/// The built-in exercise each blank one could be filled in from, by the import's strict rules for names.
struct ExerciseFiller {
    private let matcher: ExerciseNameMatcher

    init(library: [ExerciseModel]) {
        matcher = ExerciseNameMatcher(library: library)
    }

    /// Nil where nothing is blank, no name fits, or the one that fits is just as blank.
    func source(for exercise: ExerciseModel) -> ExerciseModel? {
        guard !exercise.gaps.isEmpty, let match = matcher.match(exercise.name) else { return nil }
        return exercise.filled(from: match).gaps.count < exercise.gaps.count ? match : nil
    }
}
