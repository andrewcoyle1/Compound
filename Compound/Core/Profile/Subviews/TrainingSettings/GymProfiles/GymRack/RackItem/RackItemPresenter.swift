import SwiftUI

struct RackItemDelegate {
    let host: GymProfilePresenter
    let item: RackItem
}

@Observable
@MainActor
class RackItemPresenter {

    private let interactor: GymRackInteractor
    private let router: GymRackRouter
    private let host: GymProfilePresenter
    private let opened: RackItem

    init(interactor: GymRackInteractor, router: GymRackRouter, delegate: RackItemDelegate) {
        self.interactor = interactor
        self.router = router
        host = delegate.host
        opened = delegate.item
    }

    /// As it is now.
    var item: RackItem {
        host.gymProfile.rack(opened.kind, unit: opened.unit).first { $0.id == opened.id } ?? opened
    }

    var gymName: String { host.gymProfile.name }
    var title: String { item.name ?? item.kind.oneTitle }
    var heaviest: Double { host.gymProfile.rack(item.kind, unit: item.unit).map(\.kilograms).max() ?? item.kilograms }

    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear)
    }

    func onViewDisappear() {
        host.onAppInactive()
    }

    // MARK: - How many

    var hasLimit: Bool { item.count != nil }

    func onLimitPicked(_ isLimited: Bool) {
        guard isLimited != hasLimit else { return }
        interactor.playHaptic(option: .selection)
        // One pair is what a home gym has.
        host.gymProfile.setPlateCount(isLimited ? 2 : nil, of: item)
    }

    func onCountStepped(by change: Int) {
        guard let count = item.count else { return }
        let new = min(max(count + change, 1), 40)
        guard new != count else { return }
        interactor.playHaptic(option: .selection)
        host.gymProfile.setPlateCount(new, of: item)
    }

    // MARK: - The bar that is loaded

    /// Another of the same bar is there, so which one a workout loads is a choice.
    var isChoice: Bool {
        item.kind == .bar && host.gymProfile.rack(.bar, unit: item.unit).filter { $0.ownerId == item.ownerId }.count > 1
    }

    var isLoaded: Bool {
        host.gymProfile.loadableBars.first { $0.id == item.ownerId }?.loadedBaseWeight?.id == item.entryId
    }

    func onLoadPressed() {
        guard !isLoaded, let index = host.gymProfile.loadableBars.firstIndex(where: { $0.id == item.ownerId }) else { return }
        host.gymProfile.loadableBars[index].chosenBaseWeightId = item.entryId
        interactor.playHaptic(option: .success)
    }

    // MARK: - Gone

    func onTakeOffPressed() {
        host.gymProfile.takeOffRack(item)
        interactor.trackEvent(event: Event.takenOff)
        interactor.playHaptic(option: .success)
        router.dismissScreen()
    }
}

extension RackItemPresenter {
    enum Event: LoggableEvent {
        case onAppear
        case takenOff

        var eventName: String {
            switch self {
            case .onAppear: "RackItemView_Appear"
            case .takenOff: "RackItemView_TakenOff"
            }
        }

        var parameters: [String: Any]? { nil }
        var type: LogType { .analytic }
    }
}
