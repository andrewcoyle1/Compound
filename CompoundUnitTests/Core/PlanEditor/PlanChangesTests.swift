//
//  PlanChangesTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

/// What differs from the saved plan, and taking one difference back without the others.
@MainActor
struct PlanChangesTests {

    private let saved = PlanFixtures.plan()

    private func changes(_ edited: Mesocycle, round: Int = 3) -> [PlanChange] {
        PlanChanges.changes(from: saved, to: edited, round: { _ in round })
    }

    private func edited(_ change: (inout Mesocycle) -> Void) -> Mesocycle {
        var plan = saved
        change(&plan)
        return plan
    }

    @Test func nothingChangedIsNothingToSay() {
        #expect(changes(saved).isEmpty)
    }

    /// Two edits of one exercise are one change, said from where it started.
    @Test func anExerciseIsOneChangeHoweverOftenItIsEdited() throws {
        let plan = edited {
            $0.workoutTemplates[0].exercises[0].setTargets = PlanFixtures.targets(4)
            $0.workoutTemplates[0].exercises[0].setTargets = PlanFixtures.targets(5, 6...10)
        }
        let change = try #require(changes(plan).first)
        #expect(changes(plan).count == 1)
        #expect(change.subject == .exercise(dayId: "push", slotId: "bench"))
        #expect(change.now == "5 × 6–10")
        #expect(change.detail == "was 3 × 8–12")
    }

    @Test func aChangeForOneRoundSaysSo() {
        let plan = edited {
            $0.workoutTemplates[0].exercises[0] = PlanTargets.setting(
                PlanFixtures.targets(4), on: $0.workoutTemplates[0].exercises[0], round: 3, scope: .onlyThisRound, rounds: 6
            )
        }
        #expect(changes(plan).first?.detail == "round 3 only, was 3 × 8–12")
    }

    @Test func addingTakingOutAndMovingAreEachTheirOwnChange() {
        let plan = edited {
            $0.workoutTemplates[0].exercises.append(PlanFixtures.slot("dip"))
            $0.workoutTemplates[1].exercises.removeFirst()
            $0.workoutTemplates[2].exercises.swapAt(0, 1)
            $0.numMicrocycles = 8
        }
        #expect(changes(plan).map(\.subject) == [
            .exercise(dayId: "push", slotId: "dip"),
            .exercise(dayId: "pull", slotId: "row"),
            .order(dayId: "legs"),
            .rounds
        ])
    }

    @Test func undoingOneChangeLeavesTheOthers() {
        let plan = edited {
            $0.workoutTemplates[0].exercises[0].setTargets = PlanFixtures.targets(4)
            $0.workoutTemplates[1].exercises.removeFirst()
            $0.workoutTemplates[2].exercises.swapAt(0, 1)
            $0.name = "Other"
        }
        for change in changes(plan) {
            let undone = PlanChanges.copying(change.subject, from: saved, to: plan)
            #expect(changes(undone).map(\.subject) == changes(plan).map(\.subject).filter { $0 != change.subject })
        }
    }

    @Test func whatIsPutBackGoesWhereItWas() {
        let plan = edited { $0.workoutTemplates.remove(at: 1) }
        let undone = PlanChanges.copying(.day("pull"), from: saved, to: plan)
        #expect(undone.workoutTemplates.map(\.id) == ["push", "pull", "legs"])
        let exercise = edited { $0.workoutTemplates[0].exercises.remove(at: 0) }
        let back = PlanChanges.copying(.exercise(dayId: "push", slotId: "bench"), from: saved, to: exercise)
        #expect(back.workoutTemplates[0].exercises.map(\.id) == ["bench", "press"])
    }

    /// Taking one of a pair out ends the superset, so putting it back joins them again.
    @Test func puttingBackHalfASupersetJoinsItAgain() {
        var paired = saved
        for index in 0..<2 { paired.workoutTemplates[0].exercises[index].supersetGroupId = "g" }
        var plan = paired
        plan.workoutTemplates[0].exercises.remove(at: 0)
        plan.workoutTemplates[0].exercises[0].supersetGroupId = nil
        let back = PlanChanges.copying(.exercise(dayId: "push", slotId: "bench"), from: paired, to: plan)
        #expect(back.workoutTemplates[0].exercises.map(\.supersetGroupId) == ["g", "g"])
    }

    @Test func aSwapNamesWhatItReplaced() {
        let plan = edited {
            $0.workoutTemplates[0].exercises[0] = PlanSwap.swapping($0.workoutTemplates[0].exercises[0], to: PlanFixtures.exercise("dip"))
        }
        #expect(changes(plan).map(\.title) == ["Dip"])
        #expect(changes(plan).map(\.detail) == ["instead of Bench"])
    }

    // MARK: - Swapping

    @Test func aSwapKeepsTheTargetsAndDropsTheOldNote() {
        var bench = PlanFixtures.slot("bench", sets: 4)
        bench.notes = "Elbows in"
        bench.linkURL = "https://example.com"
        bench.substituteExerciseIds = ["dip", "fly"]
        let made = PlanSwap.swapping(bench, to: PlanFixtures.exercise("dip"))
        #expect(made.id == "bench")
        #expect(made.setTargets == bench.setTargets)
        #expect(made.notes == nil)
        #expect(made.linkURL == nil)
        #expect(made.substituteExerciseIds == ["bench", "fly"])
    }

    @Test func theChoicesTrainTheSameMuscleAndOneAlreadyThereComesLast() {
        let day = PlanFixtures.day("push", [PlanFixtures.slot("bench"), PlanFixtures.slot("press")])
        let library = [
            PlanFixtures.exercise("bench"), PlanFixtures.exercise("press"), PlanFixtures.exercise("dip"),
            PlanFixtures.exercise("fly"), PlanFixtures.exercise("row", muscles: [.lats: .primary])
        ]
        var bench = day.exercises[0]
        #expect(PlanSwap.choices(for: bench, in: day, library: library, sessions: []).map(\.id) == ["dip", "fly", "press"])
        bench.substituteExerciseIds = ["row", "fly"]
        let choices = PlanSwap.choices(for: bench, in: day, library: library, sessions: [])
        #expect(choices.map(\.id) == ["row", "fly", "dip", "press"])
        #expect(choices.last?.isInWorkout == true)
    }

    @Test func aSwapSaysWhatHappensToItsMuscle() throws {
        let days = PlanFixtures.plan().workoutTemplates
        let same = try #require(PlanSwap.muscleSets(in: days, slotId: "bench", to: PlanFixtures.exercise("dip")))
        #expect(same.before == same.after)
        let other = try #require(PlanSwap.muscleSets(in: days, slotId: "bench", to: PlanFixtures.exercise("row", muscles: [.lats: .primary])))
        #expect(abs(other.before - other.after) == 3)
    }
}
