//
//  PlanNameTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

/// A plan's name, made from what is in it, and the page that changes it.
@MainActor
struct PlanNameTests {

    private final class Starts { var count = 0 }

    private let now = Date(timeIntervalSince1970: 1_767_000_000)

    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    private func days(_ names: String...) -> [WorkoutTemplateModel] {
        names.map { WorkoutTemplateModel(id: $0, authorId: "me", name: $0, exercises: [PlanFixtures.slot("bench")]) }
    }

    private func names(_ days: [WorkoutTemplateModel], taken: [String] = [], objective: OverarchingObjective? = nil) -> [String] {
        PlanNames.suggestions(for: days, taken: taken, objective: objective, now: now, calendar: utc).map(\.name)
    }

    @Test func itIsNamedAfterItsWorkouts() {
        #expect(names(days("Push Day A", "Pull", "Legs", "Push Day B")) == ["Push Pull Legs", "4-Day Plan"])
        #expect(names(days("Full Body A", "Full Body B")) == ["Full Body", "2-Day Plan"])
    }

    /// Default names say nothing, and more than four don't fit.
    @Test func withoutNamesOfTheirOwnItIsHowOften() {
        #expect(names(days("Workout A", "Workout B")) == ["2-Day Plan"])
        #expect(names(days("Push", "Pull", "Legs", "Arms", "Back")) == ["5-Day Plan"])
    }

    @Test func aGoalAddsWhenAndWhatFor() {
        #expect(names(days("Legs"), objective: .gainWeight).last == "December Build")
    }

    @Test func aNameAnotherPlanHasGetsANumber() {
        #expect(names(days("Push", "Pull"), taken: ["push pull", "Push Pull 2"]).first == "Push Pull 3")
    }

    @Test func aPlanLeftUnnamedIsSavedUnderItsFirst() async throws {
        let interactor = SpyPlanInteractor()
        var plan = PlanFixtures.plan()
        plan.name = " "
        let editor = PlanFixtures.editor(interactor, plan, isNew: true)
        #expect(editor.displayName == "Push Pull Legs")
        try await editor.save()
        #expect(interactor.saved.first?.name == "Push Pull Legs")
    }

    // MARK: - The page

    @Test func aSavedPlansNameCanBePutBack() async {
        let interactor = PlanFixtures.followed()
        let router = SpyPlanRouter()
        let presenter = PlanNamePresenter(
            interactor: interactor, router: router, delegate: PlanNameDelegate(editor: PlanFixtures.editor(interactor))
        )
        #expect(presenter.isOwn)
        #expect(presenter.finishedText != nil)
        #expect(!presenter.canPutBack)
        presenter.onSuggestionPicked(presenter.suggestions[0])
        #expect(!presenter.isOwn)
        #expect(presenter.canPutBack)
        presenter.onPutBackPressed()
        #expect(presenter.name == "Block")
        await presenter.onMainPressed()
        #expect(interactor.saved.isEmpty)
    }

    @Test func aColorIsKeptAsHexAndTheOldOneStaysOnOffer() {
        let interactor = SpyPlanInteractor()
        var plan = PlanFixtures.plan()
        plan.colour = "#123456"
        let presenter = PlanNamePresenter(
            interactor: interactor, router: SpyPlanRouter(), delegate: PlanNameDelegate(editor: PlanFixtures.editor(interactor, plan))
        )
        #expect(presenter.colours.count == PlanLook.colours.count + 1)
        #expect(presenter.isPicked(presenter.colours[0]))
        presenter.onColourPicked(.green)
        #expect(presenter.editor.plan.colour == PlanLook.hex(.green))
        #expect(presenter.isPicked(.green))
        #expect(presenter.colours.count == PlanLook.colours.count)
    }

    @Test func theLastStepOfANewPlanStartsIt() async {
        let starts = Starts()
        let interactor = SpyPlanInteractor()
        let presenter = PlanNamePresenter(
            interactor: interactor, router: SpyPlanRouter(),
            delegate: PlanNameDelegate(editor: PlanFixtures.editor(interactor, isNew: true)) { starts.count += 1 }
        )
        #expect(presenter.isStarting)
        #expect(presenter.canGoOn)
        await presenter.onMainPressed()
        #expect(starts.count == 1)
    }
}
