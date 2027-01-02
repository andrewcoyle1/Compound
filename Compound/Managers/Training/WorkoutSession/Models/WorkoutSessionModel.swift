//
//  WorkoutSession.swift
//  Compound
//
//  Created by Andrew Coyle on 23/09/2025.
//

import Foundation

struct WorkoutSessionModel: DataSyncModelProtocol, Equatable, ReplacesClearedFields {
    let id: String
    let authorId: String
    var name: String
    let workoutTemplateId: String?
    let mesocycleId: String?
    private(set) var dateCreated: Date
    private(set) var dateModified: Date
    private(set) var endedAt: Date?
    var notes: String?
    var exercises: [WorkoutExerciseModel]
    var deletedAt: Date?
    var isRestDay: Bool
    var likedByUserIds: [String]
    /// The author's `WeeklyStreak` in weeks as of finishing this session, stamped by the finish path
    /// so followers, who cannot read the author's sessions history, can see it. Absent on older
    /// sessions; those carried a day streak under `streak_count`, which is no longer read.
    var weekStreakCount: Int?
    /// Time spent paused, stamped when the workout is finished, so its duration is active time
    /// only. Absent on sessions saved before pausing was recorded and on ones never paused, which
    /// then read exactly as before.
    private(set) var pausedSeconds: TimeInterval?
    /// The Strava activity this session was uploaded as, stamped once Strava has made it. Absent
    /// on sessions never uploaded.
    var stravaActivityId: Int?
    /// The gym the session was done in, so the next one there can start on the equipment used
    /// last time (`SessionLoadChoice`). Absent on older sessions and ones done with no gym.
    var gymProfileId: String?
    /// A mesocycle's deload week (`MesocycleDeload`). Progression reads past it, so the week after
    /// a deload carries on from the week before it.
    var isDeload: Bool?
    /// The ten-minute version (`keepShortSets`). It counts as one workout for the week and the plan, and
    /// says nothing about how the whole workout goes: progression, last time and its usual length read past it.
    var isShort: Bool?
    /// Its author alone sees it. It is stored in `private_workouts` and nowhere else, and the rules refuse this
    /// field in `workout_sessions`.
    var isKeptPrivate: Bool?

    /// Whether the whole workout's own history should read this one: not a deload, and not ten minutes of it.
    var isWholeEffort: Bool { isDeload != true && isShort != true }

    init(
        id: String = UUID().uuidString,
        authorId: String,
        name: String,
        workoutTemplateId: String? = nil,
        mesocycleId: String? = nil,
        dateCreated: Date,
        dateModified: Date? = nil,
        endedAt: Date? = nil,
        notes: String? = nil,
        exercises: [WorkoutExerciseModel],
        deletedAt: Date? = nil,
        isRestDay: Bool = false,
        likedByUserIds: [String] = [],
        weekStreakCount: Int? = nil
    ) {
        self.id = id
        self.authorId = authorId
        self.name = name
        self.workoutTemplateId = workoutTemplateId
        self.mesocycleId = mesocycleId
        self.dateCreated = dateCreated
        self.dateModified = dateModified ?? dateCreated
        self.endedAt = endedAt
        self.notes = notes
        self.exercises = exercises
        self.deletedAt = deletedAt
        self.isRestDay = isRestDay
        self.likedByUserIds = likedByUserIds
        self.weekStreakCount = weekStreakCount
    }
    
    /// Stamped after the session is saved, by Strava's upload, the finish path and the reports
    /// function. The rules refuse a save that changes `hidden`.
    static let fieldsKeptWhenNil: Set<CodingKeys> = [.stravaActivityId, .weekStreakCount, .hidden]
    /// Other people's likes, which arrive while an older copy is on screen.
    static let listsOthersWrite: Set<CodingKeys> = [.likedByUserIds]

    enum CodingKeys: String, CodingKey, CaseIterable {
        case id
        case authorId = "author_id"
        case name = "name"
        case workoutTemplateId = "workout_template_id"
        case mesocycleId = "mesocycle_id"
        case dateCreated = "date_created"
        case dateModified = "date_modified"
        case endedAt = "ended_at"
        case notes
        case exercises
        case deletedAt = "deleted_at"
        case isRestDay = "is_rest_day"
        case likedByUserIds = "liked_by_user_ids"
        case weekStreakCount = "week_streak_count"
        case pausedSeconds = "paused_seconds"
        case stravaActivityId = "strava_activity_id"
        case gymProfileId = "gym_profile_id"
        case isDeload = "is_deload"
        case isShort = "is_short"
        case isKeptPrivate = "is_kept_private"
        case hidden
    }

    @MainActor
    // swiftlint:disable:next function_body_length
    init(
        id: String = UUID().uuidString,
        authorId: String,
        template: WorkoutTemplateModel,
        notes: String? = nil,
        mesocycleId: String? = nil,
        microcycleIndex: Int? = nil,
        previousWorkoutSession: WorkoutSessionModel? = nil,
        gymProfile: GymProfileModel? = nil,
        unitPreferences: [String: ExerciseUnitPreference]? = nil,
        prefill: SessionPrefill = .previousValues,
        plansSets: Bool = false,
        dateCreated: Date = .now
    ) {
        self.id = id
        self.authorId = authorId
        self.name = template.name
        self.workoutTemplateId = template.id
        self.mesocycleId = mesocycleId
        self.dateCreated = dateCreated
        self.dateModified = dateCreated
        self.endedAt = nil
        self.notes = notes
        self.deletedAt = nil
        self.isRestDay = false
        self.likedByUserIds = []
        self.gymProfileId = gymProfile?.id
        self.exercises = template.exercises.enumerated().map { (idx, exerciseModel) in
            let mode = WorkoutSessionModel.trackingMode(for: exerciseModel.exercise)
            // The week's targets: the template's override for this microcycle, else its base.
            let setTargets = exerciseModel.setTargets(forMicrocycle: microcycleIndex)
            let targetCount = setTargets.count

            // The matching exercise last time, by occurrence: an exercise the template lists twice
            // (a heavy set, then a back-off) matches each entry to its own previous exercise.
            let occurrence = template.exercises[..<idx].filter { $0.exercise.id == exerciseModel.exercise.id }.count
            let lastExercise = previousWorkoutSession?.exercise(templateId: exerciseModel.exercise.id, occurrence: occurrence)

            // The equipment it starts on, and what that makes its unit (`SessionLoadChoice`).
            let variations = exerciseModel.exercise.equipmentVariations
            let chosenVariationId = SessionLoadChoice.variationId(
                among: variations,
                previous: lastExercise,
                previousGymId: previousWorkoutSession?.gymProfileId,
                gym: gymProfile
            )
            let refs = variations.first { $0.id == chosenVariationId }?.resistanceEquipment
            let weightUnit = SessionLoadChoice.weightUnit(
                preference: unitPreferences?[exerciseModel.exercise.id],
                refs: refs,
                gym: gymProfile
            )
            // Last time speaks for this time only on the same kind of load: a dumbbell press is
            // no guide to the barbell.
            let previousExercise = lastExercise.flatMap { last in
                Self.isSameLoad(last.activeVariation?.resistanceEquipment, refs) ? last : nil
            }
            let previousSets = previousExercise?.sets
                        
            // Estimate working weight and reps from previous workout
            let (estimatedWeight, estimatedReps) = WorkoutSessionModel.estimateWorkingWeightFromPrevious(previousSets: previousSets)
            
            // Create working sets (SetTargets) and populate with previous values if available
            var workingSets = WorkoutSessionModel.defaultSets(
                trackingMode: mode,
                authorId: authorId,
                targetCount: max(targetCount, 1),
                perSide: WorkoutSessionModel.isPerSide(exerciseModel.exercise),
                setTargets: setTargets
            )
            
            // Fill the working sets the way the Initial Log Fill setting asks for: the
            // progression engine's suggestion where there is one, otherwise exactly what was
            // logged last time, and nothing at all for `.empty`.
            WorkingSetPrefill(
                prefill: prefill,
                previousSets: previousSets,
                authorId: authorId,
                exercise: exerciseModel.exercise,
                gymProfile: gymProfile,
                weightUnit: weightUnit,
                resistanceEquipment: refs,
                setTargets: setTargets,
                occurrence: occurrence
            ).apply(to: &workingSets)

            // With Workout Settings › Set Plan on, the template's drops, mini-sets and AMRAP
            // targets, laid onto the prefilled sets so each drop steps down from its set's weight
            // to one the equipment makes.
            if plansSets {
                // In some unit, so a drop off an unconstrained weight still lands on a half kilo.
                let rule = WeightRoundingRule(
                    exercise: exerciseModel.exercise,
                    gymProfile: gymProfile,
                    preferredWeightUnit: weightUnit ?? .kilograms,
                    resistanceEquipment: refs
                )
                workingSets = WorkoutSessionModel.applyingSetPlan(
                    to: workingSets,
                    setTargets: setTargets,
                    authorId: authorId,
                    rounding: rule
                )
            }
            
            // Use the first working set's weight/reps for warmup calculation, or fall back to estimated values
            let firstWorkingSet = workingSets.first
            let workingWeightKg = firstWorkingSet?.weightKg ?? estimatedWeight
            let workingReps = firstWorkingSet?.reps ?? estimatedReps
                        
            // Generate warmup sets using working weight/reps
            var warmupSets = WorkoutSessionModel.generateWarmupSets(
                trackingMode: mode,
                authorId: authorId,
                workingWeightKg: workingWeightKg,
                workingReps: workingReps,
                setTargets: setTargets,
                exercise: exerciseModel.exercise,
                gymProfile: gymProfile,
                weightUnit: weightUnit,
                resistanceEquipment: refs,
                count: exerciseModel.warmupSetCount,
                isWarm: !Self.warmedBy(exerciseModel, earlier: template.exercises[..<idx]).isEmpty
            )
            
            for index in warmupSets.indices { warmupSets[index].level = WorkoutSetModel.warmupLevel(before: firstWorkingSet?.level) }

            // Prepend warmup sets to working sets
            let allSets = warmupSets + workingSets
            
            // Re-index all sets: warmup sets first, then working sets
            let reindexedSets = allSets.enumerated().map { index, set in
                var set = set
                set.index = index + 1
                return set
            }
            
            let imageName = Constants.exerciseImageName(for: exerciseModel.exercise)
            return WorkoutExerciseModel(
                id: UUID().uuidString,
                authorId: authorId,
                templateId: exerciseModel.exercise.id,
                name: exerciseModel.exercise.name,
                trackingMode: mode,
                index: idx + 1,
                notes: nil,
                imageName: imageName,
                sets: reindexedSets,
                setTargets: setTargets,
                chosenVariationId: chosenVariationId,
                equipmentVariations: variations,
                supersetGroupId: exerciseModel.supersetGroupId,
                planNotes: exerciseModel.notes,
                planSlotId: exerciseModel.id,
                restSeconds: exerciseModel.restSeconds,
                linkURL: exerciseModel.linkURL,
                substituteExerciseIds: exerciseModel.substituteExerciseIds,
                weightUnit: weightUnit,
                loadsPerSet: SessionLoadChoice.loadsPerSet(exerciseModel.exercise),
                machineBaseKg: SessionLoadChoice.machineBaseKg(refs: refs, gym: gymProfile),
                levels: SessionLoadChoice.levels(refs: refs, gym: gymProfile)
            )
        }
    }

    /// The exercises of a plan that have warmed `exercise` by the time it starts. A superset's warm-ups all come
    /// before its first round, so its partners don't count.
    private static func warmedBy(_ exercise: WorkoutTemplateExercise, earlier: ArraySlice<WorkoutTemplateExercise>) -> [String] {
        let group = exercise.supersetGroupId
        return WarmMuscles.warmedBy(exercise.exercise.mainMuscles, earlier: earlier
            .filter { group == nil || $0.supersetGroupId != group }
            .map { WarmMuscles.Earlier(name: $0.exercise.name, mainMuscles: $0.exercise.mainMuscles, hasWorkingSet: true) })
    }

    /// Whether two variations are lifted with the same kind of load (`LoadKind`). Either side
    /// without a known load matches: there is nothing to say they differ.
    static func isSameLoad(_ lhs: [EquipmentRef]?, _ rhs: [EquipmentRef]?) -> Bool {
        guard let lhs = lhs.flatMap(LoadKind.init(refs:)), let rhs = rhs.flatMap(LoadKind.init(refs:)) else { return true }
        return lhs == rhs
    }

    /// Which appearance of its exercise `exercise` is in this workout, from 0, in `index` order:
    /// the second bench press of a workout is occurrence 1.
    func occurrence(of exercise: WorkoutExerciseModel) -> Int {
        exercises(templateId: exercise.templateId).firstIndex { $0.id == exercise.id } ?? 0
    }

    /// The `occurrence`th appearance of the exercise `templateId` in this workout, from 0.
    func exercise(templateId: String, occurrence: Int) -> WorkoutExerciseModel? {
        let matches = exercises(templateId: templateId)
        return matches.indices.contains(occurrence) ? matches[occurrence] : nil
    }

    private func exercises(templateId: String) -> [WorkoutExerciseModel] {
        exercises.filter { $0.templateId == templateId }.sorted { $0.index < $1.index }
    }

    static func trackingMode(for exercise: ExerciseModel) -> TrackingMode {
        let metrics = Set(exercise.trackableMetrics)
        let weightMetrics: Set<TrackableExerciseMetric> = [
            .weight,
            .weightPerSide,
            .weightPerSidePersistent,
            .weightPerSideAssistance
        ]
        let timeMetrics: Set<TrackableExerciseMetric> = [.duration, .durationPerSide]
        let distanceMetrics: Set<TrackableExerciseMetric> = [.distanceShort, .distanceShortPerSide, .distanceLong]

        if !metrics.isDisjoint(with: weightMetrics) {
            return .weightReps
        }
        if !metrics.isDisjoint(with: distanceMetrics) {
            return .distanceTime
        }
        if !metrics.isDisjoint(with: timeMetrics) {
            return .timeOnly
        }
        return .repsOnly
    }

    /// Whether this exercise is worked one limb at a time, so its sets are logged for both sides
    /// (`SetSide.both`), or split into a left and a right row that are the one set.
    ///
    /// Read off the metrics the exercise is tracked by, because that is the only field every
    /// exercise has. `laterality` would look like the obvious answer and is not: it is optional,
    /// user-created exercises almost always leave it empty, and only three of the seeded thirty-two
    /// set it, so it would silently classify nearly everything as two-sided.
    ///
    /// Only three of the five `*PerSide` metrics mean one side at a time. The weight ones do not:
    /// "per side" there means the plates on each end of a barbell, or one weight held in both
    /// hands, neither of which splits a set in two.
    static func isPerSide(_ exercise: ExerciseModel) -> Bool {
        let perSideMetrics: Set<TrackableExerciseMetric> = [
            .repsPerSide,
            .durationPerSide,
            .distanceShortPerSide
        ]
        return !Set(exercise.trackableMetrics).isDisjoint(with: perSideMetrics)
    }

    // Mutating methods for workout tracker
    mutating func updateExercises(_ exercises: [WorkoutExerciseModel]) {
        self.exercises = exercises
        self.dateModified = Date()
    }
    
    /// A mesocycle's deload week (`MesocycleDeload`): about half of each exercise's working sets,
    /// every weight at 90 % rounded by `rounding` (the exercise's equipment), reps as planned.
    /// Warm-ups stay, at 90 % of theirs.
    mutating func applyDeload(rounding: (WorkoutExerciseModel) -> (Double) -> Double) {
        isDeload = true
        for index in exercises.indices {
            let roundWeight = rounding(exercises[index])
            var sets = MesocycleDeload.keptSets(exercises[index].sets)
            for setIndex in sets.indices {
                guard let weight = sets[setIndex].weightKg, weight != 0 else { continue }
                sets[setIndex].weightKg = MesocycleDeload.lighterWeight(weight, round: roundWeight)
            }
            exercises[index].sets = sets
        }
    }

    /// A small start after a long gap: each exercise's warm-ups and first working set, at the planned weight.
    mutating func keepFirstSets() {
        for index in exercises.indices {
            exercises[index].sets = MesocycleDeload.keptSets(exercises[index].sets, count: { min($0, 1) })
        }
    }

    /// The most sets of a ten-minute workout.
    static let mostShortSets = 4

    /// Ten minutes of it: each exercise's warm-ups and first working set, `mostShortSets` of them at most,
    /// at the planned weight. The exercises past those are left out, so they don't read as skipped.
    mutating func keepShortSets() {
        isShort = true
        keepFirstSets()
        exercises = exercises.enumerated().filter { $0.offset < Self.mostShortSets }.map(\.element)
    }

    /// A planned drop: `percent` off the piece before, on a weight `rounding` allows (the unit's
    /// half kilogram or pound where nothing constrains it), and lighter than that piece even where
    /// the nearest weight is the piece's own. Assistance and no weight are left as they are.
    static func dropWeightKg(from parentKg: Double?, percent: Int, rounding: WeightRoundingRule?) -> Double? {
        guard let parentKg, parentKg > 0 else { return parentKg }
        let target = parentKg * (1 - Double(percent) / 100)
        guard let rounding else { return (target * 2).rounded() / 2 }
        let rounded = rounding.round(target)
        if rounded < parentKg - 0.001 { return rounded }
        return rounding.round(parentKg - rounding.minimumIncrementKg)
    }

    /// The logged working sets' weight × reps (`WorkoutSetModel.volumeKg`).
    var loggedVolumeKg: Double {
        exercises.flatMap(\.loggedWorkingSets).compactMap(\.volumeKg).reduce(0, +)
    }

    /// The logged working sets, a left/right pair counted once.
    var loggedSetCount: Int {
        exercises.reduce(0) { $0 + $1.loggedSetCount }
    }

    /// A workout that was done: finished, not deleted, and not a rest day, which a mesocycle writes
    /// ahead of time as a session already ended.
    var isFinishedWorkout: Bool {
        endedAt != nil && deletedAt == nil && !isRestDay
    }

    /// Whether it is a finished workout that counts for `day`: the day it began, also when it ended past midnight.
    /// The day is a range (`Calendar.dayRange(of:)`) so that going through a whole log works it out only once.
    func wasTrained(in day: Range<Date>) -> Bool {
        isFinishedWorkout && day.contains(dateCreated)
    }

    /// The unit the author lifted in, for what followers read of the session: the unit most of
    /// its logged sets were entered in (`WorkoutSetModel.weightUnit`), else kilograms.
    var authorWeightUnit: ExerciseWeightUnit {
        Self.authorWeightUnit(of: [self])
    }

    /// The unit most of `sessions`' logged sets were entered in, else kilograms.
    static func authorWeightUnit(of sessions: [WorkoutSessionModel]) -> ExerciseWeightUnit {
        let units = sessions.flatMap(\.exercises).flatMap(\.loggedWorkingSets).compactMap(\.weightUnit)
        let pounds = units.filter { $0 == .pounds }.count
        return pounds * 2 > units.count ? .pounds : .kilograms
    }

    /// What a finished session keeps: the sets that were logged, each stamped with its unit and
    /// load count. A set never logged was the plan; kept, it counted as done in every summary and
    /// came back as "last time" in the next session. An exercise none of whose sets were logged
    /// stays, empty, with its targets: it was planned and skipped, which adherence counts
    /// (`VolumeRecommendation`), and summaries leave it out (`doneExercises`).
    mutating func dropUnloggedSets() {
        for index in exercises.indices {
            exercises[index].sets = exercises[index].sets.filter { $0.completedAt != nil }.map(exercises[index].stamping)
        }
    }

    /// The exercises with a logged set, for what a session shows it did.
    var doneExercises: [WorkoutExerciseModel] {
        exercises.filter { $0.sets.contains { $0.completedAt != nil } }
    }

    /// `pausedSeconds` is everything spent paused up to `date`, a pause still running included, so
    /// a workout finished while paused leaves that pause out too.
    mutating func endSession(at date: Date, pausedSeconds: TimeInterval = 0) {
        self.endedAt = date
        self.dateModified = date
        self.pausedSeconds = pausedSeconds > 0 ? pausedSeconds : nil
    }

    /// How long the workout was under way, paused time left out; nil while it is running. Every
    /// screen, share card and upload that shows a session's duration reads this.
    var activeDuration: TimeInterval? {
        endedAt.map { max(0, $0.timeIntervalSince(dateCreated) - (pausedSeconds ?? 0)) }
    }

    /// Moves a completed session to a different start time, keeping however long it took. Editing
    /// when a workout happened should not silently change how long it lasted.
    mutating func updateStart(_ date: Date) {
        let duration = endedAt?.timeIntervalSince(dateCreated)
        dateCreated = date
        if let duration {
            endedAt = date.addingTimeInterval(duration)
        }
        dateModified = Date()
    }

    /// Sets how long the session lasted, in active time as `activeDuration` shows it: the end moves
    /// past the start by that plus the time spent paused. A non-positive duration would put the end
    /// before the beginning, so it is refused.
    mutating func updateDuration(_ seconds: TimeInterval) {
        guard seconds > 0 else { return }
        endedAt = dateCreated.addingTimeInterval(seconds + (pausedSeconds ?? 0))
        dateModified = Date()
    }
    
    /// Estimates working weight and reps from previous workout sets
    /// Returns the weight and reps from the first non-warmup set, if available
    static func estimateWorkingWeightFromPrevious(
        previousSets: [WorkoutSetModel]?
    ) -> (weightKg: Double?, reps: Int?) {
        guard let previousSets = previousSets else {
            return (nil, nil)
        }
                
        // Find the first non-warmup set
        if let firstWorkingSet = previousSets.first(where: { !$0.isWarmup }) {
            return (firstWorkingSet.weightKg, firstWorkingSet.reps)
        }
        
        // If no working sets found, try to use the last set regardless of warmup status
        if let lastSet = previousSets.last {
            return (lastSet.weightKg, lastSet.reps)
        }
        
        return (nil, nil)
    }
    
    /// The empty sets an exercise starts a session with.
    ///
    /// Every figure starts empty, timed and distance work included: a stored default would log as
    /// though it had been done. The fields show last time's figures as a greyed placeholder instead.
    ///
    /// `targetCount` is how many sets the user is being asked to do. An exercise worked one limb
    /// at a time gets one `both` row per set, which the tracker's Split chip can turn into a left
    /// and a right row when the sides differ.
    ///
    /// Each set takes the kind its set target asks for, so a template's drop set is logged as a
    /// drop set wherever the exercise is added, at the start or part-way through, and the reps in
    /// reserve it aims for as its starting effort, which the reps keyboard changes to what was
    /// left. A set beyond the targets stays standard.
    static func defaultSets(
        trackingMode: TrackingMode,
        authorId: String,
        targetCount: Int = 3,
        perSide: Bool = false,
        setTargets: [SetTarget] = []
    ) -> [WorkoutSetModel] {
        let count = max(targetCount, 1)
        return (1...count).map { index in
            WorkoutSetModel(
                id: UUID().uuidString,
                authorId: authorId,
                index: index,
                reps: nil,
                weightKg: nil,
                durationSec: nil,
                distanceMeters: nil,
                rpe: (index <= setTargets.count ? setTargets[index - 1].effectiveRIRTarget : nil).map(EffortScale.rpe(fromRIR:)),
                side: perSide ? .both : nil,
                kind: index <= setTargets.count ? SetKind(setTargets[index - 1].setType) : .standard,
                isWarmup: false,
                completedAt: nil,
                dateCreated: .now
            )
        }
    }

    /// The template's set plan laid onto working sets already built and prefilled, one row per
    /// target in order: a drop target is followed by its drops, each `dropStep` per cent lighter
    /// than the piece before and on a weight the equipment makes (`dropWeightKg`), a
    /// myo-rep, rest-pause or cluster target by its mini-sets at the set's weight, and an AMRAP set
    /// carries the reps it sets out to beat unless the prefill already raised them. Partials, a
    /// stretch or a hold is one piece after the set: partials and a hold at its weight, a stretch
    /// with none, and the stretch and hold timed.
    static func applyingSetPlan(
        to workingSets: [WorkoutSetModel],
        setTargets: [SetTarget],
        authorId: String,
        rounding: WeightRoundingRule? = nil
    ) -> [WorkoutSetModel] {
        workingSets.enumerated().flatMap { position, set -> [WorkoutSetModel] in
            guard position < setTargets.count, !set.isSubSet else { return [set] }
            let target = setTargets[position]
            func piece(kind: SetKind, weightKg: Double?, reps: Int? = nil, durationSec: Int? = nil) -> WorkoutSetModel {
                var piece = WorkoutSetModel(
                    id: UUID().uuidString, authorId: authorId, index: set.index, reps: reps, weightKg: weightKg,
                    durationSec: durationSec, side: set.side, kind: kind, parentSetId: set.id, isWarmup: false, dateCreated: .now
                )
                piece.level = kind == .stretch ? nil : set.level
                return piece
            }
            switch target.setType {
            case .standard:
                return [set]
            case .failure, .amrap:
                var amrap = set
                amrap.targetReps = set.targetReps ?? target.amrapTargetReps
                return [amrap]
            case .drop:
                var weight = set.weightKg
                return [set] + (0..<max(target.dropCount ?? 0, 0)).map { place in
                    weight = Self.dropWeightKg(from: weight, percent: target.dropStep, rounding: rounding)
                    var drop = piece(kind: .drop, weightKg: weight, reps: target.dropReps)
                    drop.level = WorkoutSetModel.dropLevel(from: set.level, by: place + 1)
                    return drop
                }
            case .myo, .restPause, .cluster:
                return [set] + (0..<max(target.miniSetCount ?? 0, 0)).map { _ in
                    piece(kind: .standard, weightKg: set.weightKg)
                }
            case .partials:
                return [set, piece(kind: .partials, weightKg: set.weightKg, reps: target.partialReps)]
            case .stretch:
                return [set, piece(kind: .stretch, weightKg: nil, durationSec: target.holdSeconds)]
            case .hold:
                return [set, piece(kind: .hold, weightKg: set.weightKg, durationSec: target.holdSeconds)]
            }
        }
    }

    @MainActor
    static var mock: WorkoutSessionModel {
        mocks[0]
    }
    
    @MainActor
    static var mocks: [WorkoutSessionModel] {
        // Ensure mock sessions belong to the preview/mock user and are completed so they appear in history
        let uid = "mock_user_123"

        // Ten weeks of roughly four sessions a week, rotating through the available
        // templates, with sets filled in and progressively heavier over time. Three
        // sessions all dated "now" left the contribution chart, streaks and history
        // lists looking empty.
        let templates = WorkoutTemplateModel.mocks
        guard !templates.isEmpty else { return [] }

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let weekdayOffsets = [0, 2, 4, 5] // Mon/Wed/Fri/Sat-ish cadence
        var sessions: [WorkoutSessionModel] = []
        var counter = 0

        for weeksAgo in (0...9).reversed() {
            for (dayIndex, offset) in weekdayOffsets.enumerated() {
                // Skip the odd session so the history has realistic gaps.
                if (weeksAgo + dayIndex) % 7 == 3 { continue }

                let daysAgo = weeksAgo * 7 + (6 - offset)
                guard
                    let startOfDay = calendar.date(byAdding: .day, value: -daysAgo, to: today),
                    let startedAt = calendar.date(byAdding: .hour, value: 7 + (dayIndex % 4) * 3, to: startOfDay),
                    startedAt <= .now
                else { continue }

                let template = templates[counter % templates.count]
                // Later sessions are heavier: ~1.5% per week of progression.
                let progression = 1.0 + (Double(9 - weeksAgo) * 0.015)
                let durationMinutes = 38 + (counter % 5) * 6

                var session = WorkoutSessionModel(
                    id: "session-\(counter + 1)",
                    authorId: uid,
                    template: template,
                    mesocycleId: nil,
                    dateCreated: startedAt
                )
                session.fillMockSets(progression: progression, completedAt: startedAt)
                session.endSession(at: startedAt.addingTimeInterval(TimeInterval(durationMinutes * 60)))
                session.likedByUserIds = Array(["user1", "user3", "user5"].prefix(counter % 4))
                // Roughly the weekly streak the finish path would have stamped: one longer each week.
                session.weekStreakCount = 10 - weeksAgo
                sessions.append(session)
                counter += 1
            }
        }

        return sessions.reversed()
    }

    /// Fills every working set with a plausible completed result. Without this the mock
    /// sessions carried empty sets, so volume, 1RM and set-count analytics all read zero.
    @MainActor
    private mutating func fillMockSets(progression: Double, completedAt: Date) {
        for exerciseIndex in exercises.indices {
            let baseWeight = 30.0 + Double((exerciseIndex % 4) * 15)
            for setIndex in exercises[exerciseIndex].sets.indices {
                var set = exercises[exerciseIndex].sets[setIndex]
                if set.isWarmup {
                    set.reps = 10
                    set.weightKg = ((baseWeight * 0.5 * progression) / 2.5).rounded() * 2.5
                } else {
                    set.reps = 10 - setIndex
                    set.weightKg = ((baseWeight * progression) / 2.5).rounded() * 2.5
                    set.rpe = min(10, 7 + Double(setIndex))
                }
                set.completedAt = completedAt.addingTimeInterval(TimeInterval(180 * (setIndex + 1)))
                exercises[exerciseIndex].sets[setIndex] = set
            }
        }
    }

    // MARK: - Report moderation

    /// Set by the `onReportCreated` function once three people have reported this session; the
    /// rules stop the author changing it. Absent on almost every session.
    var hidden: Bool?

    /// Whether the feed leaves this session out for `readerId`. A hidden session is still shown
    /// to its author, who would otherwise see their own workout vanish without explanation.
    func isHidden(from readerId: String?) -> Bool {
        hidden == true && readerId != authorId
    }
}
