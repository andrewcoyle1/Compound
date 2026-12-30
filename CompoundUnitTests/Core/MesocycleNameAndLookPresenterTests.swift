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

/// The colour and icon editor reached from the plan editor.
///
/// It takes the mesocycle's colour as a hex string and hands one back, so the risk is the round
/// trip: a colour that does not survive being parsed and re-encoded changes every time the sheet
/// is opened and saved.
@MainActor
struct MesocycleFlowColourIconEditorTests {

    private final class Interactor: SpyGlobalInteractor, EditMesocycleColourIconInteractor { }

    private final class Router: EditMesocycleColourIconRouter {
        let router: AnyRouter = TestRouting.anyRouter
    }

    /// Records what the sheet handed back, since the dismissal it also performs goes through a
    /// `GlobalRouter` extension method that a double cannot intercept.
    private final class SaveRecorder {
        private(set) var saves: [(colour: String, icon: String)] = []

        func record(_ colour: String, _ icon: String) {
            saves.append((colour, icon))
        }
    }

    private func makeScreen(
        colour: String = "#FF0000",
        icon: String = "flag"
    ) -> (EditMesocycleColourIconPresenter, SaveRecorder) {
        let recorder = SaveRecorder()
        let presenter = EditMesocycleColourIconPresenter(
            colour: colour,
            icon: icon,
            onSave: { recorder.record($0, $1) },
            interactor: Interactor(),
            router: Router()
        )
        return (presenter, recorder)
    }

    @Test("Test The Editor Opens On The Programs Colour And Icon")
    func testTheEditorOpensOnTheMesocyclesColourAndIcon() {
        let (presenter, _) = makeScreen(colour: "#00FF00", icon: "sailboat.fill")

        #expect(presenter.selectedColour.asHex() == "#00FF00")
        #expect(presenter.selectedIcon == "sailboat.fill")
    }

    /// Opening the sheet and saving without touching anything must give back exactly what it was
    /// given, or the mesocycle's colour drifts a little every time settings are opened.
    @Test("Test Saving Without Changing Anything Gives The Same Colour Back")
    func testSavingWithoutChangingAnythingGivesTheSameColourBack() {
        let (presenter, recorder) = makeScreen(colour: "#00FF00", icon: "sailboat.fill")

        presenter.onSavePressed()

        #expect(recorder.saves.first?.colour == "#00FF00")
        #expect(recorder.saves.first?.icon == "sailboat.fill")
    }

    @Test("Test A Chosen Colour And Icon Are Handed Back")
    func testAChosenColourAndIconAreHandedBack() {
        let (presenter, recorder) = makeScreen()

        presenter.onColourPressed(Color(hex: "#123456"))
        presenter.onIconPressed("gamecontroller")
        presenter.onSavePressed()

        #expect(recorder.saves.first?.colour == "#123456")
        #expect(recorder.saves.first?.icon == "gamecontroller")
    }

    @Test("Test Cancelling Changes Nothing")
    func testCancellingChangesNothing() {
        let (presenter, recorder) = makeScreen()

        presenter.onColourPressed(.green)
        presenter.onCancelPressed()

        #expect(recorder.saves.isEmpty)
    }

    @Test("Test The Editor Offers The Programs Palette")
    func testTheEditorOffersTheMesocyclesPalette() {
        let (presenter, _) = makeScreen()

        #expect(presenter.colours == MesocycleIconPresenter.defaultColours)
        #expect(presenter.icons == MesocycleIconPresenter.defaultIcons)
    }
}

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
