//
//  GymRackPresenterTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
import SwiftUI
@testable import Compound

/// A gym as what is on its rack: adding to it, changing one thing, and picking a machine by its picture.
@MainActor
struct GymRackPresenterTests {

    private final class Interactor: SpyGlobalInteractor, GymProfileInteractor, GymRackInteractor {
        var currentUser: UserModel?
        var allExercises: [ExerciseModel] = []
        var gymProfiles: [GymProfileModel] = []
        private(set) var savedProfiles: [GymProfileModel] = []

        func saveGymProfile(profile: GymProfileModel, image: PlatformImage?) async throws { savedProfiles.append(profile) }
        func updateFavouriteGymProfileId(profileId: String?) async throws { }
    }

    private final class Router: SpyScreenRouter, GymProfileRouter, GymRackRouter {
        private(set) var machines: RackMachinesDelegate?
        private(set) var stack: EditWeightRangeDelegate?
        private(set) var list: GymProfileDelegate?
        private(set) var dismissals = 0

        func showRackAddView(delegate: RackAddDelegate) { record("add \(delegate.kind)") }
        func showBarWeighView(presenter: RackAddPresenter) { record("weigh") }
        func showRackItemView(delegate: RackItemDelegate) { record("item") }
        private(set) var levels: MachineLevelsDelegate?
        func showMachineLevelsView(delegate: MachineLevelsDelegate) { levels = delegate }
        func showRackMachinesView(delegate: RackMachinesDelegate) { machines = delegate }
        func showGymEquipmentListView(delegate: GymProfileDelegate) { list = delegate }
        func showEditWeightRangeView(delegate: EditWeightRangeDelegate) { stack = delegate }
        func dismissScreen() { dismissals += 1 }
        func dismissLastScreen() { record("back") }

        func showEditFreeWeightView(freeWeight: Binding<FreeWeights>) { record("editFreeWeight") }
        func showEditLoadableBarView(loadableBar: Binding<LoadableBars>) { record("editLoadableBar") }
        func showEditFixedWeightBarView(fixedWeightBar: Binding<FixedWeightBars>) { record("editFixedWeightBar") }
        func showEditBandView(band: Binding<Bands>) { record("editBand") }
        func showEditBodyWeightView(bodyWeight: Binding<BodyWeights>) { record("editBodyWeight") }
        func showEditLoadableAccessoryView(loadableAccessory: Binding<LoadableAccessoryEquipment>) { record("editLoadableAccessory") }
        func showEditStackMachineView<Machine: StackMachine>(machine: Binding<Machine>) { record("editStackMachine") }
        func showEditPlateLoadedMachineView(plateLoadedMachine: Binding<PlateLoadedMachine>) { record("editPlateLoadedMachine") }
        func showAddGymMachineView(delegate: AddGymMachineDelegate) { record("addMachine") }
    }

    private let interactor = Interactor()
    private let router = Router()

    private func makeHost(_ gym: GymProfileModel? = nil) -> GymProfilePresenter {
        GymProfilePresenter(interactor: interactor, router: router, gymProfile: gym ?? RackFixtures.gym, saveDelay: .seconds(60))
    }

    // MARK: - Adding

    private func adding(_ kind: RackKind, to host: GymProfilePresenter) -> RackAddPresenter {
        RackAddPresenter(interactor: interactor, router: router, delegate: RackAddDelegate(host: host, kind: kind))
    }

    @Test("A small plate says what it does for a bar, goes on the rack and closes the page")
    func addsPlate() {
        let host = makeHost()
        let presenter = adding(.plate, to: host)
        #expect(presenter.weight == 0.5)
        #expect(presenter.steps?.now == 1)
        #expect(presenter.steps?.before == 5)

        presenter.onAddPressed()

        #expect(host.gymProfile.rack(.plate, unit: .kilograms).last?.weight == 0.5)
        #expect(host.hasUnsavedChanges)
        #expect(router.dismissals == 1)
    }

    @Test("One that is there already can't be added again")
    func repeats() {
        let host = makeHost()
        let presenter = adding(.plate, to: host)

        presenter.onWeightChanged(20)
        #expect(presenter.isRepeat)
        presenter.onAddPressed()

        #expect(!host.hasUnsavedChanges)
        #expect(router.dismissals == 0)
    }

    @Test("A bar weighed at home goes back to adding it")
    func weighsBar() {
        let presenter = adding(.bar, to: makeHost())

        presenter.onNoNumberPressed()
        presenter.onWeighed(BarWeighing(with: 90, without: 80))
        presenter.onWeighedPressed()
        #expect(presenter.weight == 10)

        presenter.onNoNumberPressed()
        presenter.onCantWeighPressed()
        #expect(presenter.isUnweighed)
        #expect(router.shown == ["weigh", "back", "weigh", "back"])
        #expect(router.dismissals == 0)
    }

    @Test("A zero too many is asked about, and put right in one tap")
    func slips() {
        let presenter = adding(.plate, to: makeHost())
        presenter.onFigurePressed()
        presenter.onTyped(KeypadEntry(150, fractionDigits: 2, wholeDigits: 3))
        #expect(presenter.slip == 15)

        presenter.onSlipPressed()

        #expect(presenter.weight == 15)
        #expect(presenter.slip == nil)
        #expect(presenter.typing == nil)
    }

    @Test("A whole rack of dumbbells at once, leaving those already there")
    func manyDumbbells() {
        let host = makeHost()
        let presenter = adding(.dumbbell, to: host)
        presenter.onManyPicked(true)
        #expect(!presenter.canAdd)

        for weight in [10, 12.5, 15, 17.5] { presenter.onRackWeightPressed(weight) }
        presenter.onRackWeightPressed(17.5)
        presenter.onRackWeightTouched(15)
        #expect(presenter.picked == [12.5, 15])
        presenter.onAddPressed()

        #expect(host.gymProfile.rack(.dumbbell, unit: .kilograms).map(\.weight) == [10, 12.5, 15, 20])
    }

    @Test("What travels in a bag goes on the rack of each gym")
    func inBag() async {
        let host = makeHost()
        interactor.gymProfiles = [host.gymProfile, GymProfileModel(authorId: "me", name: "Work")]
        let presenter = adding(.plate, to: host)
        presenter.isInBag = true
        presenter.onAddPressed()
        #expect(host.gymProfile.rack(.plate, unit: .kilograms).last?.weight == 0.5)
        #expect(await TestManagers.eventually { interactor.savedProfiles.count == 1 })
        #expect(interactor.savedProfiles.first?.name == "Work")
        #expect(interactor.savedProfiles.first?.rack(.plate, unit: .kilograms).contains { $0.weight == 0.5 } == true)
    }

    @Test("A bar that can't be weighed can be added, and typing a weight takes that back")
    func unweighedBar() {
        let presenter = adding(.bar, to: makeHost())
        presenter.onNoNumberPressed()
        presenter.onCantWeighPressed()
        #expect(presenter.isUnweighed)
        #expect(presenter.weight == 0)
        #expect(presenter.canAdd)
        presenter.onWeighed(BarWeighing(with: 96.2, without: 81.2))
        presenter.onWeighedPressed()
        #expect(presenter.weight == 15)
        #expect(!presenter.isUnweighed)
    }

    @Test("Another kind starts again on a usual weight")
    func changesKind() {
        let presenter = adding(.plate, to: makeHost())
        presenter.onWeightChanged(3)
        presenter.onKindPicked(.dumbbell)
        #expect(presenter.weight == 12)
        presenter.onUnitPicked(.pounds)
        #expect(presenter.weight == 25)
        #expect(presenter.isOtherUnit)
    }

    // MARK: - One thing

    private func changing(_ item: RackItem, on host: GymProfilePresenter) -> RackItemPresenter {
        RackItemPresenter(interactor: interactor, router: router, delegate: RackItemDelegate(host: host, item: item))
    }

    @Test("How many of a plate there are, from no limit to a pair and up")
    func counts() throws {
        let host = makeHost()
        let presenter = changing(try #require(host.gymProfile.rack(.plate, unit: .kilograms).first), on: host)
        #expect(!presenter.hasLimit)

        presenter.onLimitPicked(true)
        presenter.onCountStepped(by: 1)
        #expect(presenter.item.count == 3)
        presenter.onCountStepped(by: -9)
        #expect(presenter.item.count == 1)
        presenter.onLimitPicked(false)
        #expect(presenter.item.count == nil)
    }

    @Test("Which of two bars a workout loads")
    func loadsBar() throws {
        let host = makeHost()
        host.gymProfile.putOnRack(RackDraft(kind: .bar, weight: 15, unit: .kilograms))
        let presenter = changing(try #require(host.gymProfile.rack(.bar, unit: .kilograms).first), on: host)
        #expect(presenter.isChoice)
        #expect(!presenter.isLoaded)

        presenter.onLoadPressed()

        #expect(presenter.isLoaded)
        #expect(host.gymProfile.loadableBars[0].loadedBaseWeight?.baseWeight == 15)
    }

    @Test("Taken off the rack, the page closes")
    func takesOff() throws {
        let host = makeHost()
        let presenter = changing(try #require(host.gymProfile.rack(.dumbbell, unit: .kilograms).first), on: host)

        presenter.onTakeOffPressed()

        #expect(host.gymProfile.rack(.dumbbell, unit: .kilograms).map(\.weight) == [20])
        #expect(router.dismissals == 1)
    }

    // MARK: - Machines

    /// A gym with every machine there is, none switched on.
    private var bareGym: GymProfileModel {
        var gym = RackFixtures.gym
        for index in gym.cableMachines.indices { gym.cableMachines[index].isActive = false }
        for index in gym.pinLoadedMachines.indices { gym.pinLoadedMachines[index].isActive = false }
        for index in gym.plateLoadedMachines.indices { gym.plateLoadedMachines[index].isActive = false }
        return gym
    }

    @Test("A machine is picked by its picture and switched on, then its own page opens")
    func picksMachine() throws {
        let host = makeHost(bareGym)
        let rack = GymRackPresenter(interactor: interactor, router: router, host: host)
        rack.onAddMachinePressed()
        let delegate = try #require(router.machines)
        let presenter = RackMachinesPresenter(interactor: interactor, router: router, delegate: delegate)
        let choice = try #require(presenter.choices.first { $0.ref.kind == .cableMachine && !$0.isHere })

        presenter.onPressed(choice)
        presenter.onAddPressed()

        #expect(rack.machines.map(\.name) == [choice.name])
        #expect(router.dismissals == 1)
        #expect(router.stack?.equipmentName == choice.name)
    }

    @Test("The same machine again is a second one, with its own name")
    func secondMachine() throws {
        let host = makeHost(bareGym)
        let presenter = RackMachinesPresenter(interactor: interactor, router: router, delegate: RackMachinesDelegate(host: host) { _, _ in })
        let first = try #require(presenter.choices.first { $0.ref.kind == .cableMachine })
        presenter.onPressed(first)
        presenter.onAddPressed()
        #expect(presenter.picked?.isHere == true)
        presenter.onAddPressed()

        let machines = GymRackPresenter(interactor: interactor, router: router, host: host).machines
        #expect(machines.count == 2)
        #expect(Set(machines.map(\.name)).count == 2)
        #expect(machines.filter(\.isCustom).count == 1)
    }

    @Test("A stack changed on its own page is changed in the gym")
    func editsStack() throws {
        let host = makeHost(bareGym)
        let id = try #require(host.gymProfile.cableMachines.first { !$0.ranges.isEmpty }?.id)
        host.binding(for: \.cableMachines, id: id, fallback: host.gymProfile.cableMachines[0]).wrappedValue.isActive = true
        let rack = GymRackPresenter(interactor: interactor, router: router, host: host)
        rack.onMachinePressed(try #require(rack.machines.first))
        let delegate = try #require(router.stack)
        let presenter = EditWeightRangePresenter(interactor: GymEquipmentInteractor(), router: GymEquipmentRouter(), delegate: delegate)

        presenter.stack.setSlabCount(8)

        let stackId = delegate.range.wrappedValue.id
        let saved = host.gymProfile.cableMachines.first { $0.id == id }?.ranges.first { $0.id == stackId }
        #expect(saved?.pinPositions.count == 8)
    }

    @Test("A machine with only numbers on it opens on them, and its levels are kept in the gym")
    func levels() throws {
        let host = makeHost(bareGym)
        let id = try #require(host.gymProfile.cableMachines.first { !$0.ranges.isEmpty }?.id)
        host.binding(for: \.cableMachines, id: id, fallback: host.gymProfile.cableMachines[0]).wrappedValue.isActive = true
        let rack = GymRackPresenter(interactor: interactor, router: router, host: host)
        let machine = try #require(rack.machines.first)
        rack.onOnlyNumbersPressed(machine)
        try #require(router.levels).levels.wrappedValue = 15
        #expect(host.gymProfile.cableMachines.first { $0.id == id }?.levels == 15)
        #expect(router.stack == nil)

        rack.onMachinePressed(machine)
        #expect(router.stack == nil)
        #expect(router.levels?.levels.wrappedValue == 15)
    }

    @Test("What is changed in the full list comes back to the rack")
    func listHandsBack() throws {
        let host = makeHost()
        let rack = GymRackPresenter(interactor: interactor, router: router, host: host)
        rack.onEverythingElsePressed()
        var gym = host.gymProfile
        gym.putOnRack(RackDraft(kind: .plate, weight: 15, unit: .kilograms))

        let onEdited = try #require(router.list?.onEdited)
        onEdited(gym)

        #expect(rack.items(.plate).map(\.weight) == [20, 15, 10, 2.5])
        #expect(!host.hasUnsavedChanges)
    }
}
