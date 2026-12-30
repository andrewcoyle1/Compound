//
//  EquipmentPickerPresenterTests.swift
//  CompoundUnitTests
//
//  Created by Andrew Coyle on 21/09/2026.
//

import Testing
import Foundation
import SwiftUI
@testable import Compound

// MARK: - Shared scaffolding

/// A mutable value reachable through a `Binding`. `Binding`'s accessors are `@Sendable`, so the
/// box has to be main-actor isolated and reached through `assumeIsolated`.
@MainActor
private final class EquipmentRefBox {
    var value: [EquipmentRef] = []
    var binding: Binding<[EquipmentRef]> {
        Binding(
            get: { MainActor.assumeIsolated { self.value } },
            set: { newValue in MainActor.assumeIsolated { self.value = newValue } }
        )
    }
}

private struct LiftedEquipment: GymEquipmentItem {
    static var kind: EquipmentKind { .freeWeight }
    let id: String
    var typeId: String { id }
    let name: String
    var imageName: String? { nil }
    var description: String? { nil }
    var isActive = true
}

private let dumbbell = AnyEquipment(LiftedEquipment(id: "dumbbell", name: "Dumbbell"))
private let barbell = AnyEquipment(LiftedEquipment(id: "barbell", name: "Barbell"))

// MARK: - Equipment Picker

/// The sheet that picks what one way to do an exercise uses.
///
/// It owns nothing and writes straight into the binding the row handed it. Its one behaviour is
/// that a row is a toggle, so tapping a chosen item takes it back out rather than adding a second
/// copy of it to the variation.
@MainActor
struct EquipmentPickerPresenterTests {

    private final class Interactor: SpyGlobalInteractor, EquipmentPickerInteractor { }

    private final class Router: EquipmentPickerRouter {
        let router: AnyRouter = TestRouting.anyRouter
    }

    private func makeScreen() -> (EquipmentPickerPresenter, Interactor) {
        let interactor = Interactor()
        return (EquipmentPickerPresenter(interactor: interactor, router: Router()), interactor)
    }

    @Test("Test Pressing An Item Selects It And Pressing It Again Deselects It")
    func testPressingAnItemSelectsItAndPressingItAgainDeselectsIt() {
        let (presenter, interactor) = makeScreen()
        let box = EquipmentRefBox()
        presenter.onSelect(item: barbell, binding: box.binding)
        #expect(box.value == [barbell.ref])
        presenter.onSelect(item: barbell, binding: box.binding)
        #expect(box.value.isEmpty)
        #expect(interactor.playedHaptics.map { "\($0)" } == ["selection", "selection"])
    }

    /// A variation can combine equipment — a barbell in a rack — so choosing a second item adds to
    /// the first rather than replacing it, and deselecting one leaves the other behind.
    @Test("Test Several Items Can Be Held At Once")
    func testSeveralItemsCanBeHeldAtOnce() {
        let (presenter, _) = makeScreen()
        let box = EquipmentRefBox()
        presenter.onSelect(item: barbell, binding: box.binding)
        presenter.onSelect(item: dumbbell, binding: box.binding)
        presenter.onSelect(item: barbell, binding: box.binding)
        #expect(box.value == [dumbbell.ref])
    }

    @Test("Test Appearing Is Tracked As A Screen View")
    func testAppearingIsTrackedAsAScreenView() {
        let (presenter, interactor) = makeScreen()
        presenter.onViewAppear()
        presenter.onViewDisappear()
        #expect(interactor.trackedScreenEventNames == ["EquipmentPickerView_Appear"])
        #expect(interactor.trackedEventNames == ["EquipmentPickerView_Disappear"])
    }
}
