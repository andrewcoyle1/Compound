//
//  ActiveMesocyclePresenter+Round.swift
//  Compound
//
//  The round on the Training tab: the workout that is big, the others beside it, and what the foot says.
//

import Foundation

extension ActiveMesocyclePresenter {

    /// The next workout of the plan, when its round is the one on screen.
    func next(in items: [MicrocycleItem]) -> MicrocycleItem? {
        items.first { $0.timing == .current && $0.isOpenWorkout }
    }

    /// The one that is big: the one tapped, else the next, else the first.
    func picked(in items: [MicrocycleItem]) -> MicrocycleItem? {
        items.first { $0.id == pickedItemId && !$0.isRest } ?? next(in: items) ?? items.first { !$0.isRest }
    }

    /// The small ones. In a round of up to four places a rest day has its own; in a longer one it is a mark
    /// on the workout before it.
    func others(in items: [MicrocycleItem]) -> [MicrocycleItem] {
        let pickedId = picked(in: items)?.id
        let showsRests = Self.restsHavePlaces(items)
        return items.filter { $0.id != pickedId && (showsRests || !$0.isRest) }
    }

    static func restsHavePlaces(_ items: [MicrocycleItem]) -> Bool {
        // A rest before every workout has none to be a mark on.
        items.count <= 4 || items.first?.isRest == true
    }

    /// A rest day follows it, and has no place of its own.
    func restAfter(_ item: MicrocycleItem, in items: [MicrocycleItem]) -> MicrocycleItem? {
        guard !Self.restsHavePlaces(items), let index = items.firstIndex(where: { $0.id == item.id }) else { return nil }
        let after = items.index(after: index)
        return items.indices.contains(after) && items[after].isRest ? items[after] : nil
    }

    /// Its place among the round's workouts, from 1.
    func number(of item: MicrocycleItem, in items: [MicrocycleItem]) -> Int? {
        items.filter { !$0.isRest }.firstIndex { $0.id == item.id }.map { $0 + 1 }
    }

    // MARK: - The rounds

    func rings(of mesocycle: Mesocycle) -> [RoundRing] {
        progress(of: mesocycle).cycles.enumerated().map { index, slots in
            let workouts = slots.filter { !$0.isRest }
            let done = workouts.count { $0.completedSessionId != nil }
            return RoundRing(id: index + 1, fraction: workouts.isEmpty ? 0 : Double(done) / Double(workouts.count))
        }
    }

    /// Every round of each of the plan's days, by the day's place in it.
    func marks(of mesocycle: Mesocycle) -> [Int: [RoundMark]] {
        let progress = progress(of: mesocycle)
        let nextId = progress.next?.id
        let sessions = Dictionary(workoutSessions.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var marks: [Int: [RoundMark]] = [:]
        for (index, slot) in progress.cycles.enumerated().flatMap({ index, slots in slots.map { (index, $0) } }) {
            let kind: RoundMark.Kind
            switch slot.state {
            case .done(let sessionId, _): kind = .done(lifted: sessions[sessionId].flatMap { lifted($0.loggedVolumeKg) })
            case .skipped: kind = .skipped
            case .open where slot.id == nextId: kind = .next
            case .open where MesocycleSchedule.isDeload(cycleIndex: index + 1, of: mesocycle): kind = .easy
            case .open, .beforeStart: kind = .open
            }
            marks[slot.position, default: []].append(RoundMark(
                id: index + 1,
                kind: kind,
                isShown: index == displayedCycleIndex,
                isUnderWay: kind == .next && activeSession?.workoutTemplateId == slot.dayPlan.id
            ))
        }
        return marks
    }

    func lifted(_ kilograms: Double) -> String? {
        LiftedWeight.short(kilograms, isPounds: currentUser?.submittedWeightUnitPreference == .pounds)
    }

    // MARK: - The big one

    /// The workout as its round trains it: that round's sets, cut in an easy round.
    func planned(_ item: MicrocycleItem) -> WorkoutTemplateModel {
        item.workoutTemplate.trained(inRound: displayedCycleIndex + 1, isEasy: lightDay(item.workoutTemplate) != nil)
    }

    /// The round on screen is easy, or this workout was made lighter for today.
    func lightDay(_ template: WorkoutTemplateModel) -> LightDay? {
        interactor.lightDay(for: template.id, round: displayedCycleIndex + 1, of: interactor.activeMesocycleRun?.mesocycle) ?? (isDeloadCycle ? .easyRound : nil)
    }

    /// "Next up, then a rest day"
    func label(of item: MicrocycleItem, in items: [MicrocycleItem]) -> String {
        let label: String
        if isUnderWay(item) {
            label = String(localized: "Under way")
        } else if let session = session(of: item) {
            label = String(localized: "Done \(session.dateCreated.formatted(.dateTime.month(.abbreviated).day()))")
        } else if item.isSkipped {
            label = String(localized: "Skipped")
        } else if item.isBeforeStart {
            label = String(localized: "Before you joined")
        } else if item.id == next(in: items)?.id {
            label = String(localized: "Next up")
        } else if item.timing == .current {
            label = String(localized: "Later this round")
        } else {
            label = String(localized: "Round \(displayedCycleIndex + 1)")
        }
        guard restAfter(item, in: items) != nil else { return label }
        return String(localized: "\(label), then a rest day")
    }

    func session(of item: MicrocycleItem) -> WorkoutSessionModel? {
        item.completedSessionId.flatMap { id in workoutSessions.first { $0.id == id } }
    }

    func isUnderWay(_ item: MicrocycleItem) -> Bool {
        item.timing == .current && item.isOpenWorkout && activeSession?.workoutTemplateId == item.workoutTemplate.id
    }

    // MARK: - The foot

    /// How long it takes, or took.
    func footFigure(of item: MicrocycleItem) -> String {
        if let session = session(of: item) {
            return String(localized: "\(max(1, Int(((session.activeDuration ?? 0) / 60).rounded()))) min")
        }
        let usual = TodaysWorkoutCardPresenter.estimatedDuration(
            of: item.workoutTemplate, round: displayedCycleIndex + 1, isLight: lightDay(item.workoutTemplate) != nil, history: workoutSessions
        )
        return TodaysWorkoutCardPresenter.aboutText(usual)
    }

    /// "13 sets, round 3 of 6"
    func footDetail(of item: MicrocycleItem) -> String {
        if let session = session(of: item) {
            return [Format.sets(Double(session.loggedSetCount)), lifted(session.loggedVolumeKg)].compactMap { $0 }.joined(separator: ", ")
        }
        let sets = Format.sets(Double(planned(item).plannedSets))
        let phase: String? = switch periodisationPhase {
        case .hypertrophy: String(localized: "hypertrophy")
        case .strength: String(localized: "strength")
        case .power: String(localized: "power")
        case nil: nil
        }
        return [sets, String(localized: "round \(displayedCycleIndex + 1) of \(cycleCount)"), phase].compactMap { $0 }.joined(separator: ", ")
    }

    /// Only a workout of the round under way can be started.
    func canStart(_ item: MicrocycleItem) -> Bool { item.timing == .current && item.isOpenWorkout }

    // MARK: - Actions

    /// Its page, or the workout it became.
    func onBigPressed(_ item: MicrocycleItem) {
        if isUnderWay(item) {
            router.showWorkoutTrackerView()
        } else if let id = item.completedSessionId {
            openCompletedSession(sessionId: id)
        } else {
            showWorkout(item, allowsStart: canStart(item))
        }
    }

    /// Straight into the tracker, on its round's targets.
    func onStartPressed(_ item: MicrocycleItem) {
        guard canStart(item) else { return }
        if isUnderWay(item) {
            router.showWorkoutTrackerView()
            return
        }
        let start: @Sendable () -> Void = { [weak self] in
            Task { @MainActor in await self?.start(item) }
        }
        let resume: @Sendable () -> Void = { [weak self] in
            Task { @MainActor in self?.router.showWorkoutTrackerView() }
        }
        if checkForActiveWorkout(onResumeWorkout: resume, onStartNewWorkout: start) { start() }
    }

    private func start(_ item: MicrocycleItem) async {
        interactor.trackEvent(event: Event.startWorkoutStart)
        do {
            try await interactor.startWorkout(
                for: item.workoutTemplate,
                in: item.mesocycleId,
                microcycleIndex: (item.slot?.cycleIndex ?? displayedCycleIndex) + 1,
                isDeloadCycle: lightDay(item.workoutTemplate) != nil
            )
            interactor.trackEvent(event: Event.startWorkoutSuccess)
            router.showWorkoutTrackerView()
        } catch {
            interactor.trackEvent(event: Event.startWorkoutFail(error: error))
            router.showSimpleAlert(title: String(localized: "Could Not Start Workout"), subtitle: String(localized: "Please try again."))
        }
    }
}
