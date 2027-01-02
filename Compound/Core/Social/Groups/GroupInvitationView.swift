//
//  GroupInvitationView.swift
//  Compound
//

import SwiftUI

struct GroupInvitationDelegate {
    let group: FriendGroup
}

@MainActor
protocol GroupInvitationInteractor: GlobalInteractor, GroupSharing {
    var currentUser: UserModel? { get }
    var followingUsers: [UserModel] { get }
    func getUser(userId: String) async throws -> UserModel
}

extension CoreInteractor: GroupInvitationInteractor { }

@MainActor
protocol GroupInvitationRouter: GlobalRouter { }

extension CoreRouter: GroupInvitationRouter { }

@Observable
@MainActor
final class GroupInvitationPresenter {
    private let interactor: GroupInvitationInteractor
    private let router: GroupInvitationRouter
    let group: FriendGroup

    private(set) var isAnswering = false
    private var fetchedUsers: [String: UserModel] = [:]

    init(interactor: GroupInvitationInteractor, router: GroupInvitationRouter, delegate: GroupInvitationDelegate) {
        self.interactor = interactor
        self.router = router
        self.group = delegate.group
    }

    private func user(_ id: String) -> UserModel? {
        interactor.followingUsers.first { $0.userId == id } ?? fetchedUsers[id]
    }

    private func name(_ id: String) -> String { ChallengeDetailPresenter.firstName(user(id)) }

    /// Whoever asks, then the others.
    private var memberIds: [String] { [group.ownerId] + group.memberIds.filter { $0 != group.ownerId } }

    var faces: [AskedHeader.Face] {
        let hues = SharedBar.hues(for: memberIds)
        return memberIds.map { AskedHeader.Face(id: $0, name: name($0), imageUrl: user($0)?.profileImageNameCalculated, hue: hues[$0]) }
    }

    var title: String { String(localized: "\(name(group.ownerId)) asks you into \(group.name)") }

    var detail: String {
        memberIds.count == 1
            ? String(localized: "\(name(group.ownerId)) is in it.")
            : String(localized: "\(CircleWords.list(memberIds.map(name))) are in it.")
    }

    /// What they'll see depends on who the reader lets see their workouts, which joining doesn't change.
    var seen: String {
        interactor.currentUser?.isPrivate == true
            ? String(localized: "Like “3 of 4”. Someone who doesn’t follow you can’t open your workouts.")
            : String(localized: "Like “3 of 4”. Who can open your workouts doesn’t change.")
    }

    func onViewAppear() {
        interactor.trackScreenEvent(event: AnyLoggableEvent(eventName: "GroupInvitationView_Appear"))
    }

    func load() async {
        for id in memberIds where user(id) == nil {
            // Silent: someone who can't be fetched is "Someone".
            fetchedUsers[id] = try? await interactor.getUser(userId: id)
        }
    }

    func onJoinPressed() {
        guard !isAnswering else { return }
        isAnswering = true
        Task {
            do {
                try await interactor.joinGroup(group)
                interactor.trackEvent(eventName: "GroupInvitationView_Join_Success", parameters: nil, type: .analytic)
                interactor.playHaptic(option: .success)
                router.dismissScreen()
                DeepLink.group(id: group.id).post()
                await loadWeeks()
            } catch {
                isAnswering = false
                interactor.trackEvent(eventName: "GroupInvitationView_Join_Fail", parameters: error.eventParameters, type: .severe)
                router.showAlert(title: String(localized: "Unable to Join"), error: error)
            }
        }
    }

    /// The others' weeks can be read only once the yes has reached the server.
    private func loadWeeks() async {
        for wait in [Duration.seconds(1), .seconds(2), .seconds(4)] {
            try? await Task.sleep(for: wait)
            if (try? await interactor.refreshGroupWeeks(groupId: group.id)) != nil { return }
        }
    }

    func onNotNowPressed() {
        guard !isAnswering else { return }
        isAnswering = true
        Task {
            do {
                try await interactor.declineInvitation(id: group.id)
            } catch {
                interactor.trackEvent(eventName: "GroupInvitationView_NotNow_Fail", parameters: error.eventParameters, type: .warning)
            }
            router.dismissScreen()
        }
    }
}

/// Somebody asks. The reader is in nothing, and nobody hears anything, until a button is pressed.
struct GroupInvitationView: View {
    @State var presenter: GroupInvitationPresenter

    var body: some View {
        PlanPage(title: "", subtitle: "") {
            AskedHeader(faces: presenter.faces, title: presenter.title, detail: presenter.detail)
            ProgressNote(symbol: Symbol.shown, title: String(localized: "They’ll see your plates and your week"), detail: presenter.seen)
            ProgressNote(
                symbol: Symbol.locked, title: String(localized: "A workout kept to yourself stays out"),
                detail: String(localized: "And nobody here can nudge you unless you follow them back.")
            )
            ProgressNote(
                symbol: "rectangle.portrait.and.arrow.right", title: String(localized: "Leave whenever you like"),
                detail: String(localized: "Nobody is told.")
            )
        }
        .footActions(staysWhole: true) {
            AskedFoot(isAnswering: presenter.isAnswering, onJoin: presenter.onJoinPressed, onNotNow: presenter.onNotNowPressed)
        }
        .onAppear { presenter.onViewAppear() }
        .task { await presenter.load() }
    }
}

extension CoreBuilder {
    func groupInvitationView(router: AnyRouter, delegate: GroupInvitationDelegate) -> some View {
        GroupInvitationView(presenter: GroupInvitationPresenter(
            interactor: interactor, router: CoreRouter(router: router, builder: self), delegate: delegate
        ))
    }
}

extension CoreRouter {
    func showGroupInvitationView(delegate: GroupInvitationDelegate) {
        router.showScreen(.push) { router in builder.groupInvitationView(router: router, delegate: delegate) }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.groupInvitationView(router: router, delegate: GroupInvitationDelegate(group: FriendGroup.mocks[1]))
    }
}
