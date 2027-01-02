//
//  ActiveWorkout+Tiles.swift
//  Compound
//
//  The sets across the top of the tracker, one tile each, and what the button and the card over it
//  say about the set that comes next.
//

import Foundation

/// One set across the top of the tracker.
struct SetTile: Identifiable, Equatable {
    enum State: Equatable {
        case done
        case now
        case upcoming
    }

    let id: String
    let exerciseId: String
    /// "W", "2", "2L", or a superset member's letter. `nil` for a mini-set, whose figure says it.
    let label: String?
    /// "10", "+5", "0:45"; `nil` until the set has one.
    let figure: String?
    /// "60 kg", "400 m".
    let detail: String?
    let state: State
    let isWarmup: Bool
    /// The right half of a pair, drawn against its left.
    let joinsPrevious: Bool
    /// "Set 2, logged, 60 kilograms, 11 reps".
    let spoken: String
    /// Logged, even while it is the one being fixed and so drawn as now.
    var isLogged = false
}

extension ActiveWorkout {

    /// With more sets than this the tiles scroll, and leave their unit out.
    static let tilesThatFit = 5

    /// The open exercise's sets in order, or a superset's in rounds, with the one being worked on
    /// marked. `nowId` is that set, which may be a logged one being fixed.
    static func tiles(
        for members: [WorkoutExerciseModel],
        nowId: String?,
        units: (WorkoutExerciseModel) -> ExerciseUnitPreference
    ) -> [SetTile] {
        let rows = members.count > 1 ? supersetOrder(members) : members.flatMap { member in member.sets.map { (member, $0) } }
        let isLong = rows.count > tilesThatFit
        return rows.enumerated().map { index, row in
            let (exercise, set) = row
            let previous = index > 0 ? rows[index - 1].1 : nil
            let unit = units(exercise)
            let state: SetTile.State = set.id == nowId ? .now : set.completedAt == nil ? .upcoming : .done
            let name = tileName(of: set, in: exercise, members: members)
            let rowState: SetRowState = state == .now ? .current : state == .done ? .done : .upcoming
            return SetTile(
                id: set.id,
                exerciseId: exercise.id,
                label: tileLabel(of: set, in: exercise, members: members),
                figure: tileFigure(of: set, in: exercise),
                detail: tileDetail(of: set, in: exercise, units: unit, isLong: isLong),
                state: state,
                isWarmup: set.isWarmup,
                joinsPrevious: set.side == .right && previous?.side == .left && !set.isSubSet,
                spoken: rowSpokenLabel(name: name, state: rowState, figures: spokenFigures(
                    of: set, trackingMode: exercise.trackingMode, unit: unit.weightUnit, distanceUnit: unit.distanceUnit
                )),
                isLogged: set.completedAt != nil
            )
        }
    }

    /// Each member's warm-ups, then the working sets in rounds.
    private static func supersetOrder(_ members: [WorkoutExerciseModel]) -> [(WorkoutExerciseModel, WorkoutSetModel)] {
        blockRows(members, letter: "A").flatMap { row -> [(WorkoutExerciseModel, WorkoutSetModel)] in
            guard let member = members.first(where: { $0.id == row.exerciseId }) else { return [] }
            switch row.kind {
            case .loggedWarmups:
                return member.sets.filter { $0.isWarmup && $0.completedAt != nil }.map { (member, $0) }
            case .set(let id, _):
                return member.sets.first { $0.id == id }.map { [(member, $0)] } ?? []
            }
        }
    }

    private static func tileLabel(of set: WorkoutSetModel, in exercise: WorkoutExerciseModel, members: [WorkoutExerciseModel]) -> String? {
        let warmup = String(localized: "W", comment: "A warm-up set, on its tile")
        if members.count > 1, !set.isSubSet {
            let letter = memberLetter(of: exercise, in: members)
            return set.isWarmup ? letter.map { "\($0)·\(warmup)" } : letter
        }
        if set.isWarmup { return warmup }
        guard let subKind = set.subSetKind else { return setNumberLabel(for: set, in: exercise) }
        return subKind == .drop ? String(localized: "Drop") : set.kind.pieceName
    }

    /// The set's name in words: "Set 2L", "Warm-up set", "Set 2, drop set 1".
    static func tileName(of set: WorkoutSetModel, in exercise: WorkoutExerciseModel, members: [WorkoutExerciseModel]) -> String {
        let name = set.isWarmup
            ? String(localized: "Warm-up set")
            : [String(localized: "Set \(setNumberLabel(for: set, in: exercise))"), subSetName(of: set, in: exercise.sets)]
                .compactMap { $0 }.joined(separator: ", ")
        return members.count > 1 ? "\(exercise.name), \(name)" : name
    }

    private static func tileFigure(of set: WorkoutSetModel, in exercise: WorkoutExerciseModel) -> String? {
        if set.isTimedPiece || exercise.trackingMode == .timeOnly || exercise.trackingMode == .distanceTime {
            return set.durationSec.map { Format.duration(TimeInterval($0)) }
        }
        guard let reps = set.reps else { return nil }
        return set.subSetKind == .mini && set.kind == .standard ? "+\(reps)" : "\(reps)"
    }

    private static func tileDetail(
        of set: WorkoutSetModel,
        in exercise: WorkoutExerciseModel,
        units: ExerciseUnitPreference,
        isLong: Bool
    ) -> String? {
        switch exercise.trackingMode {
        case .weightReps:
            if set.subSetKind == .mini { return nil }
            if let level = set.level { return isLong ? "\(level)" : set.levelText }
            guard let load = set.loadKg, load != 0 else { return set.bands?.first }
            guard isLong else { return Format.weight(kg: load, unit: units.weightUnit) }
            return WeightStepper.format(UnitConversion.convertWeight(load, to: units.weightUnit))
        case .distanceTime:
            return set.distanceMeters.map { Format.distance(meters: $0, exerciseUnit: units.distanceUnit) }
        case .repsOnly, .timeOnly:
            return nil
        }
    }

    /// "A", "B": a superset member's place in it.
    static func memberLetter(of exercise: WorkoutExerciseModel, in members: [WorkoutExerciseModel]) -> String? {
        members.firstIndex { $0.id == exercise.id }.flatMap(letter)
    }

    // MARK: - The button

    /// "Log Set 2", "Log Warm-Up", "Log Left", "Log A", "Log 5 More", and with another exercise's
    /// set next, "Log Set 1 of Lat Pulldown".
    static func logButtonTitle(for set: WorkoutSetModel, in exercise: WorkoutExerciseModel, exercises: [WorkoutExerciseModel], openExerciseId: String?) -> String {
        let members = supersetBlock(containing: exercise.id, in: exercises)
        let isOpen = exercise.id == openExerciseId || members?.contains { $0.id == openExerciseId } == true
        guard isOpen else {
            return set.isWarmup
                ? String(localized: "Log Warm-Up of \(exercise.name)")
                : String(localized: "Log Set \(exercise.workingSetNumber(for: set)) of \(exercise.name)")
        }
        if let subKind = set.subSetKind { return logPieceTitle(for: set, subKind) }
        if let members, let letter = memberLetter(of: exercise, in: members) { return String(localized: "Log \(letter)") }
        if set.isWarmup { return String(localized: "Log Warm-Up") }
        switch set.side {
        case .left: return String(localized: "Log Left")
        case .right: return String(localized: "Log Right")
        case .both, nil: return String(localized: "Log Set \(exercise.workingSetNumber(for: set))")
        }
    }

    /// The button for a drop, a mini-set or the piece after a set.
    private static func logPieceTitle(for set: WorkoutSetModel, _ subKind: SubSetKind) -> String {
        switch (subKind, set.kind) {
        case (.drop, _): String(localized: "Log Drop")
        case (_, .partials): String(localized: "Log Partials")
        case (_, .stretch): String(localized: "Log Stretch")
        case (_, .hold): String(localized: "Log Hold")
        default: set.reps.map { String(localized: "Log \($0) More") } ?? String(localized: "Log Mini-Set")
        }
    }

    // MARK: - What comes after

    /// The set after `setId`, once that one is logged.
    static func setAfter(_ setId: String, in exercises: [WorkoutExerciseModel], now: Date = Date()) -> (exerciseId: String, setId: String)? {
        var exercises = exercises
        guard let exerciseIndex = exercises.firstIndex(where: { $0.sets.contains { $0.id == setId } }),
              let setIndex = exercises[exerciseIndex].sets.firstIndex(where: { $0.id == setId }) else { return nil }
        exercises[exerciseIndex].sets[setIndex].completedAt = now
        return nextLog(in: exercises, currentExerciseId: exercises[exerciseIndex].id)
    }

    /// Working sets still to log, a left/right pair counted once. Warm-ups aren't counted, as they
    /// aren't in what was done.
    static func setsLeft(in exercises: [WorkoutExerciseModel]) -> Int {
        exercises.reduce(0) { $0 + $1.sets.filter { $0.completedAt == nil && !$0.isSubSet && !$0.isWarmup }.pairedSetCount }
    }

    /// Moves a logged set, with its drops and mini-sets, onto another exercise measured the same
    /// way: it goes after the sets already logged there, and takes one open set's place, so the
    /// workout stays as long as it was.
    static func moving(setId: String, to targetId: String, in exercises: [WorkoutExerciseModel]) -> [WorkoutExerciseModel]? {
        guard let from = exercises.firstIndex(where: { $0.sets.contains { $0.id == setId } }),
              let target = exercises.firstIndex(where: { $0.id == targetId }), from != target,
              exercises[from].trackingMode == exercises[target].trackingMode,
              exercises[from].isPerSide == exercises[target].isPerSide else { return nil }
        let ids = Set(idsRemovedByDeleting(setId, in: exercises[from].sets))
        let moved = exercises[from].sets.filter { ids.contains($0.id) }
        guard moved.contains(where: { $0.completedAt != nil }) else { return nil }

        var updated = exercises
        updated[from].sets.removeAll { ids.contains($0.id) }
        var sets = updated[target].sets
        if let open = sets.first(where: { $0.completedAt == nil && !$0.isWarmup && !$0.isSubSet }) {
            let replaced = Set(idsRemovedByDeleting(open.id, in: sets))
            sets.removeAll { replaced.contains($0.id) }
        }
        let position = sets.lastIndex { $0.completedAt != nil }.map { $0 + 1 } ?? sets.firstIndex { !$0.isWarmup } ?? sets.count
        sets.insert(contentsOf: moved, at: position)
        for index in sets.indices { sets[index].index = index + 1 }
        updated[target].sets = sets
        return updated
    }

    /// Whether `target` could take a set logged on `exercise` by mistake: measured alike.
    static func canTakeSet(from exercise: WorkoutExerciseModel, _ target: WorkoutExerciseModel) -> Bool {
        target.id != exercise.id && target.trackingMode == exercise.trackingMode && target.isPerSide == exercise.isPerSide
    }
}
