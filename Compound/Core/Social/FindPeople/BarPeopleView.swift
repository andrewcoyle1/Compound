//
//  BarPeopleView.swift
//  Compound
//
//  Who is on the shared bar: the friends picked here, or with none picked whoever trained last. Only people who
//  follow the reader back can be.
//

import SwiftUI

@MainActor
protocol BarPeopleInteractor: GlobalInteractor {
    var currentUser: UserModel? { get }
    var followingUsers: [UserModel] { get }
    var workoutSessions: [WorkoutSessionModel] { get }
    var followingWorkoutSessions: [WorkoutSessionModel] { get }
    var privateUserSettings: PrivateUserSettings { get }
    func updatePrivateUserSettings(_ change: (inout PrivateUserSettings) -> Void) async throws
}

extension CoreInteractor: BarPeopleInteractor { }

@MainActor
protocol BarPeopleRouter: GlobalRouter { }

extension CoreRouter: BarPeopleRouter { }

@Observable
@MainActor
class BarPeoplePresenter {
    private let interactor: BarPeopleInteractor
    private let router: BarPeopleRouter

    /// Who is on it as the page opens, then as they are tapped.
    private(set) var picked: Set<String>

    init(interactor: BarPeopleInteractor, router: BarPeopleRouter) {
        self.interactor = interactor
        self.router = router
        let friends = Self.friends(of: interactor)
        picked = Set(
            SharedBar.friends(
                from: friends, settings: interactor.privateUserSettings,
                sessions: interactor.workoutSessions + interactor.followingWorkoutSessions
            ).map(\.userId)
        )
    }

    private static func friends(of interactor: BarPeopleInteractor) -> [UserModel] {
        guard let reader = interactor.currentUser else { return [] }
        let settings = interactor.privateUserSettings
        return interactor.followingUsers
            .filter { user in
                user.userId != reader.userId
                    && user.follows(reader.userId)
                    && !reader.hasBlocked(user.userId)
                    && !settings.hasMuted(user.userId)
            }
            .sorted { ($0.commonNameCalculated ?? "").localizedCaseInsensitiveCompare($1.commonNameCalculated ?? "") == .orderedAscending }
    }

    var friends: [UserModel] { Self.friends(of: interactor) }

    static let most = SharedBar.mostPeople - 1

    var isFull: Bool { picked.count >= Self.most }

    var hasChosen: Bool { !(interactor.privateUserSettings.barUserIds ?? []).isEmpty }

    func isPicked(_ user: UserModel) -> Bool { picked.contains(user.userId) }

    func onViewAppear() {
        interactor.trackEvent(eventName: "BarPeopleView_Appear", parameters: nil, type: .analytic)
    }

    /// With the bar full, someone has to come off before another goes on.
    func onPicked(_ user: UserModel) {
        if picked.contains(user.userId) {
            picked.remove(user.userId)
        } else if isFull {
            interactor.playHaptic(option: .warning)
        } else {
            picked.insert(user.userId)
        }
    }

    func onSavePressed() async {
        let ids = friends.map(\.userId).filter(picked.contains)
        guard !ids.isEmpty else { return }
        await save(ids)
    }

    func onWhoeverTrainedPressed() async {
        await save([])
    }

    private func save(_ ids: [String]) async {
        do {
            try await interactor.updatePrivateUserSettings { $0.barUserIds = ids }
            interactor.trackEvent(eventName: "BarPeopleView_Save", parameters: ["count": ids.count], type: .analytic)
            interactor.playHaptic(option: .success)
            router.dismissScreen()
        } catch {
            interactor.trackEvent(eventName: "BarPeopleView_Save_Fail", parameters: error.eventParameters, type: .severe)
            router.showAlert(title: String(localized: "Unable to Change Your Bar"), error: error)
        }
    }
}

struct BarPeopleView: View {
    @State var presenter: BarPeoplePresenter

    var body: some View {
        PlanPage(title: String(localized: "On Your Bar"), subtitle: String(localized: "you, and up to \(BarPeoplePresenter.most) friends")) {
            PersonPicker(users: presenter.friends, isPicked: presenter.isPicked, onPick: presenter.onPicked)
            if presenter.isFull, presenter.friends.count > BarPeoplePresenter.most {
                ProgressNote(
                    symbol: Symbol.info,
                    title: String(localized: "The bar is full"),
                    detail: String(localized: "Tap someone to take them off first. More plates than that are too thin to tell apart.")
                )
            }
        }
        .footActions(foldsBesideTab: true) {
            Button("Put Them on the Bar", systemImage: Symbol.selected) { Task { await presenter.onSavePressed() } }
                .buttonStyle(.platePrimaryWide)
                .disabled(presenter.picked.isEmpty)
            if presenter.hasChosen {
                Button("Whoever Trained Last") { Task { await presenter.onWhoeverTrainedPressed() } }
                    .buttonStyle(.plateQuietWide)
                    .leftOutWhenFolded()
            }
        }
        .onAppear { presenter.onViewAppear() }
    }
}

extension CoreBuilder {
    func barPeopleView(router: AnyRouter) -> some View {
        BarPeopleView(presenter: BarPeoplePresenter(interactor: interactor, router: CoreRouter(router: router, builder: self)))
    }
}

extension CoreRouter {
    func showBarPeopleView() {
        router.showScreen(.push) { router in builder.barPeopleView(router: router) }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    return RouterView { builder.barPeopleView(router: $0) }
}
