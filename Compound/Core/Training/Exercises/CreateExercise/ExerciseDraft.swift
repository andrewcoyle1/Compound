//
//  ExerciseDraft.swift
//  Compound
//

import Foundation

/// An exercise being made or changed. A new one starts as most are: weight and reps.
struct ExerciseDraft: Equatable {

    /// What each set of it writes down. Anything rarer is picked under `other`.
    enum Log: CaseIterable {
        case weightReps, reps, time, other

        var name: String {
            switch self {
            case .weightReps: return String(localized: "Weight, reps")
            case .reps: return String(localized: "Reps")
            case .time: return String(localized: "Time")
            case .other: return String(localized: "More")
            }
        }

        fileprivate var metrics: [TrackableExerciseMetric] {
            switch self {
            case .weightReps: return [.weight, .reps]
            case .reps: return [.reps]
            case .time: return [.duration]
            case .other: return []
            }
        }
    }

    /// Why it can't be made yet.
    enum Missing {
        case name, metric, equipment
    }

    var name = ""
    private(set) var metrics: [TrackableExerciseMetric] = Log.weightReps.metrics
    /// Picking the metrics one by one, also when the two picked are a usual pair.
    private var picksMetrics = false
    /// Each way to do it: a barbell on a bench, or two dumbbells.
    var ways: [EquipmentVariation] = [EquipmentVariation()]
    private(set) var isBodyweight = false
    /// How much of the body it moves, in percent.
    var bodyShare = 0
    private(set) var muscles: [Muscles: MuscleTargetType] = [:]
    var type: ExerciseType?
    var laterality: Laterality?
    var rangeOfMotion = 0
    var stability = 0
    var otherNames = ""
    var notes = ""

    static let otherNamesLimit = 300

    init() { }

    init(_ exercise: ExerciseModel) {
        name = exercise.name
        metrics = exercise.trackableMetrics
        if !exercise.equipmentVariations.isEmpty { ways = exercise.equipmentVariations }
        isBodyweight = exercise.isBodyweight
        bodyShare = exercise.bodyWeightContribution
        muscles = exercise.muscleGroups
        type = exercise.type
        laterality = exercise.laterality
        rangeOfMotion = exercise.rangeOfMotion
        stability = exercise.stability
        otherNames = exercise.alternateNames.joined(separator: ", ")
        notes = exercise.description ?? ""
    }

    // MARK: - What you log

    var log: Log {
        get { picksMetrics ? .other : Log.allCases.first { $0.metrics == metrics } ?? .other }
        set {
            picksMetrics = newValue == .other
            if newValue != .other { setMetrics(newValue.metrics) }
        }
    }

    var firstMetric: TrackableExerciseMetric? {
        get { metrics.first }
        set { setMetrics([newValue, secondMetric].compactMap { $0 }) }
    }

    var secondMetric: TrackableExerciseMetric? {
        get { metrics.dropFirst().first }
        set { setMetrics([firstMetric, newValue].compactMap { $0 }) }
    }

    /// A weight on the bar and "just your body" can't both be true, so the one picked last wins.
    private mutating func setMetrics(_ new: [TrackableExerciseMetric]) {
        metrics = new.count == 2 && new[0] == new[1] ? [new[0]] : new
        if ExerciseDefinitionRules.bodyweightConflict(isBodyweight: isBodyweight, metrics: metrics) {
            isBodyweight = false
            bodyShare = 0
        }
    }

    // MARK: - What you use

    mutating func setBodyweight(_ isOn: Bool) {
        isBodyweight = isOn
        bodyShare = isOn ? ExerciseDefinitionRules.bodyweightContributionPreset : 0
        guard isOn else { return }
        metrics.removeAll { ExerciseDefinitionRules.loadedMetrics.contains($0) }
        if metrics.isEmpty { metrics = [.reps] }
    }

    func equipment(ofWay id: String) -> [EquipmentRef] {
        ways.first { $0.id == id }.map { $0.resistanceEquipment + $0.supportEquipment } ?? []
    }

    /// What holds or steadies you is kept apart from what you lift.
    mutating func setEquipment(_ refs: [EquipmentRef], ofWay id: String) {
        guard let index = ways.firstIndex(where: { $0.id == id }) else { return }
        ways[index].supportEquipment = refs.filter(Self.isSupport)
        ways[index].resistanceEquipment = refs.filter { !Self.isSupport($0) }
    }

    /// There is always one to fill in.
    mutating func removeWay(_ id: String) {
        guard ways.count > 1 else { return }
        ways.removeAll { $0.id == id }
    }

    private static func isSupport(_ ref: EquipmentRef) -> Bool {
        ref.kind == .supportEquipment || ref.kind == .accessoryEquipment
    }

    // MARK: - What it trains

    mutating func tap(_ muscle: Muscles) { muscles.tap(muscle) }

    func count(_ target: MuscleTargetType) -> Int { muscles.values.count { $0 == target } }

    // MARK: - Making it

    var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Without what says nothing: spaces round the name, and ways with no equipment.
    var tidied: ExerciseDraft {
        var draft = self
        draft.name = trimmedName
        draft.ways = ways.filter { !$0.resistanceEquipment.isEmpty || !$0.supportEquipment.isEmpty }
        return draft
    }

    var missing: Missing? {
        if trimmedName.isEmpty { return .name }
        if metrics.isEmpty { return .metric }
        if !isBodyweight, !ways.contains(where: { !$0.resistanceEquipment.isEmpty }) { return .equipment }
        return nil
    }

    func model(authorId: String, now: Date = .now) -> ExerciseModel {
        ExerciseModel(
            authorId: authorId,
            name: trimmedName,
            description: notes.trimmingCharacters(in: .whitespacesAndNewlines),
            trackableMetrics: metrics,
            type: type,
            laterality: laterality,
            muscleGroups: muscles,
            isBodyweight: isBodyweight,
            // One with nothing in it would count as possible in every gym. Body-weight work keeps its own:
            // an assisted pull-up is loaded through its machine.
            equipmentVariations: ways.filter { !$0.resistanceEquipment.isEmpty || !$0.supportEquipment.isEmpty },
            rangeOfMotion: rangeOfMotion,
            stability: stability,
            bodyWeightContribution: bodyShare,
            alternateNames: otherNames.components(separatedBy: ",")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty },
            isSystemExercise: false,
            dateCreated: now,
            dateModified: now
        )
    }

    /// The same exercise with what was changed: its id, maker, picture and dates stay.
    func applied(to exercise: ExerciseModel) -> ExerciseModel {
        let new = model(authorId: exercise.authorId)
        var exercise = exercise
        exercise.name = new.name
        exercise.trackableMetrics = new.trackableMetrics
        exercise.equipmentVariations = new.equipmentVariations
        exercise.isBodyweight = new.isBodyweight
        exercise.bodyWeightContribution = new.bodyWeightContribution
        exercise.muscleGroups = new.muscleGroups
        exercise.type = new.type
        exercise.laterality = new.laterality
        exercise.rangeOfMotion = new.rangeOfMotion
        exercise.stability = new.stability
        exercise.alternateNames = new.alternateNames
        exercise.description = (new.description ?? "").isEmpty ? nil : new.description
        return exercise
    }
}
