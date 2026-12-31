//
//  MesocycleNameAndLookPresenterTests.swift
//  CompoundUnitTests
//
//  Created by Andrew Coyle on 21/09/2026.
//

import Testing
import Foundation
import SwiftUI
@testable import Compound

/// The sheet for renaming a day of the mesocycle.
///
/// A day's name is what the dashboard matches logged sessions against, so a name that is blank or
/// padded with spaces is worse than no rename at all.
@MainActor
struct MesocycleFlowRenameDayPlanPresenterTests {

    private final class Interactor: SpyGlobalInteractor, RenameWorkoutTemplateModelInteractor { }

    private final class Router: RenameWorkoutTemplateModelRouter {
        let router: AnyRouter = TestRouting.anyRouter
    }

    /// The dismissal that accompanies a save goes through a `GlobalRouter` extension method, which
    /// a double cannot intercept — so only the handed-back name is recorded.
    private final class SaveRecorder {
        private(set) var saves: [String] = []

        func record(_ name: String) {
            saves.append(name)
        }
    }

    private func makeScreen(initialName: String = "Push") -> RenameWorkoutTemplateModelPresenter {
        RenameWorkoutTemplateModelPresenter(
            interactor: Interactor(),
            router: Router(),
            initialName: initialName
        )
    }

    @Test("Test The Sheet Opens On The Days Current Name")
    func testTheSheetOpensOnTheDaysCurrentName() {
        let presenter = makeScreen()

        #expect(presenter.nameText == "Push")
        #expect(presenter.canSave)
    }

    @Test("Test A Blank Name Cannot Be Saved")
    func testABlankNameCannotBeSaved() {
        let presenter = makeScreen()
        presenter.nameText = "   "

        #expect(!presenter.canSave)
    }

    /// Pressing save with only spaces typed must not rename the day to nothing, even if the button
    /// were somehow reachable.
    @Test("Test Saving A Blank Name Renames Nothing")
    func testSavingABlankNameRenamesNothing() {
        let presenter = makeScreen()
        let recorder = SaveRecorder()
        presenter.nameText = "  "

        presenter.onSavePressed(onSave: { recorder.record($0) })

        #expect(recorder.saves.isEmpty)
    }

    /// Stray spaces around a typed name would make the day fail to match the sessions logged
    /// against it, so the name is trimmed on the way out.
    @Test("Test A Typed Name Is Trimmed On The Way Out")
    func testATypedNameIsTrimmedOnTheWayOut() {
        let presenter = makeScreen()
        let recorder = SaveRecorder()
        presenter.nameText = "  Leg Day  "

        presenter.onSavePressed(onSave: { recorder.record($0) })

        #expect(recorder.saves == ["Leg Day"])
    }
}
