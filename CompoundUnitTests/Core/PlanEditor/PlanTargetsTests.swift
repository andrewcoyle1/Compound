//
//  PlanTargetsTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

/// A change to an exercise from one round on, or for that round alone.
@MainActor
struct PlanTargetsTests {

    private func sets(_ exercise: WorkoutTemplateExercise, rounds: Int = 6) -> [Int] {
        (1...rounds).map { exercise.setTargets(forMicrocycle: $0).count }
    }

    @Test func fromNowOnLeavesTheRoundsBeforeIt() {
        let made = PlanTargets.setting(PlanFixtures.targets(4), on: PlanFixtures.slot("bench"), round: 3, scope: .fromNowOn, rounds: 6)
        #expect(sets(made) == [3, 3, 4, 4, 4, 4])
        #expect(made.setTargetsByMicrocycle.count == 1)
    }

    @Test func fromTheFirstRoundItIsThePlansOwnTargets() {
        let made = PlanTargets.setting(PlanFixtures.targets(4), on: PlanFixtures.slot("bench"), round: 1, scope: .fromNowOn, rounds: 6)
        #expect(made.setTargets.count == 4)
        #expect(made.setTargetsByMicrocycle.isEmpty)
    }

    @Test func oneRoundAloneGoesBackAfterwards() {
        let made = PlanTargets.setting(PlanFixtures.targets(5), on: PlanFixtures.slot("bench"), round: 3, scope: .onlyThisRound, rounds: 6)
        #expect(sets(made) == [3, 3, 5, 3, 3, 3])
    }

    @Test func theLastRoundAloneHasNothingToGoBackTo() {
        let made = PlanTargets.setting(PlanFixtures.targets(5), on: PlanFixtures.slot("bench"), round: 6, scope: .onlyThisRound, rounds: 6)
        #expect(sets(made) == [3, 3, 3, 3, 3, 5])
        #expect(made.setTargetsByMicrocycle.map(\.fromMicrocycle) == [6])
    }

    /// Later rounds with targets of their own give way to "from now on", and are named so that it can be said.
    @Test func fromNowOnReplacesLaterRoundsOwnTargets() {
        var bench = PlanFixtures.slot("bench")
        bench.setTargetsByMicrocycle = [MicrocycleSetTargets(fromMicrocycle: 5, setTargets: PlanFixtures.targets(6))]
        #expect(PlanTargets.laterRounds(of: bench, after: 3, rounds: 6) == [5])
        let now = PlanTargets.setting(PlanFixtures.targets(4), on: bench, round: 3, scope: .fromNowOn, rounds: 6)
        #expect(sets(now) == [3, 3, 4, 4, 4, 4])
        let once = PlanTargets.setting(PlanFixtures.targets(4), on: bench, round: 3, scope: .onlyThisRound, rounds: 6)
        #expect(sets(once) == [3, 3, 4, 3, 6, 6])
    }

    @Test func settingWhatAlreadyHoldsChangesNothing() {
        let bench = PlanFixtures.slot("bench")
        for scope in PlanScope.allCases {
            let made = PlanTargets.setting(PlanFixtures.targets(3), on: bench, round: 3, scope: scope, rounds: 6)
            #expect(PlanTargets.isSame(made, bench))
        }
    }

    // MARK: - Sets, reps and words

    @Test func anAddedSetRepeatsTheLastOneAndIsItsOwn() {
        let targets = PlanTargets.withSets(4, PlanFixtures.targets(3, 6...8))
        #expect(targets.map(\.setNumber) == [1, 2, 3, 4])
        #expect(targets[3].minReps == 6)
        #expect(Set(targets.map(\.id)).count == 4)
        #expect(PlanTargets.withSets(0, targets).count == 1)
    }

    @Test func repsAndRepsLeftAreNilWhenTheSetsDiffer() {
        var targets = PlanFixtures.targets(3)
        #expect(PlanTargets.reps(targets) == 8...12)
        #expect(PlanTargets.repsLeft(targets) == 2)
        #expect(PlanTargets.text(targets) == "3 × 8–12")
        targets[2].maxReps = 15
        targets[2].rirTarget = 0
        #expect(PlanTargets.reps(targets) == nil)
        #expect(PlanTargets.repsLeft(targets) == nil)
        #expect(PlanTargets.text(targets) == Format.sets(3))
        #expect(PlanTargets.reps([]) == nil)
    }

    @Test func oneCountOfRepsReadsAsOne() {
        #expect(PlanTargets.text(PlanFixtures.targets(5, 5...5)) == "5 × 5")
    }

    // MARK: - Minutes

    @Test func anAddedSetAddsTheSameTimeToTheWorkout() {
        let saved = PlanFixtures.day("push", [PlanFixtures.slot("bench", sets: 4)])
        let edited = PlanFixtures.day("push", [PlanFixtures.slot("bench", sets: 6)])
        let before = PlanMinutes.seconds(of: saved, saved: saved, history: [])
        let after = PlanMinutes.seconds(of: edited, saved: saved, history: [])
        #expect(after - before == 2 * PlanMinutes.perSet * 60)
        #expect(PlanMinutes.seconds(of: edited, saved: nil, history: []) == 6 * PlanMinutes.perSet * 60)
        #expect(PlanMinutes.seconds(of: PlanFixtures.day("rest", []), saved: nil, history: []) == 0)
    }
}
