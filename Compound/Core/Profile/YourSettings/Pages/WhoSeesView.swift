//
//  WhoSeesView.swift
//  Compound
//
//  Who sees your workouts, what nobody ever sees, and the people you muted or blocked, on one page.
//

import SwiftUI

@MainActor
protocol WhoSeesInteractor: GlobalInteractor {
    var currentUser: UserModel? { get }
    func updatePrivacy(isPrivate: Bool) async throws
    func fetchUsers(userIds: [String]) async throws -> [UserModel]
    func unblockUser(userId: String) async throws
    var privateUserSettings: PrivateUserSettings { get }
    func updatePrivateUserSettings(_ change: (inout PrivateUserSettings) -> Void) async throws
}

extension CoreInteractor: WhoSeesInteractor { }

@MainActor
protocol WhoSeesRouter: GlobalRouter {
    func showSocialProfileView(delegate: SocialProfileDelegate)
}

extension CoreRouter: WhoSeesRouter { }

@Observable
@MainActor
class WhoSeesPresenter {
    private let interactor: WhoSeesInteractor
    private let router: WhoSeesRouter

    private var pending: Bool?
    /// The names of the people muted and blocked, once they load. Offline they stay without one.
    private(set) var people: [String: UserModel] = [:]

    init(interactor: WhoSeesInteractor, router: WhoSeesRouter) {
        self.interactor = interactor
        self.router = router
    }

    var isPrivate: Bool { pending ?? interactor.currentUser?.isPrivate ?? false }

    var blockedIds: [String] { interactor.currentUser?.blockedUserIds ?? [] }

    var mutedIds: [String] { interactor.privateUserSettings.mutedUserIds ?? [] }

    func name(_ userId: String) -> String {
        people[userId]?.commonNameCalculated
            ?? (blockedIds.contains(userId) ? String(localized: "Someone you blocked") : String(localized: "Someone you muted"))
    }

    func onViewAppear() async {
        interactor.trackEvent(eventName: "WhoSeesView_Appear", parameters: nil, type: .analytic)
        let ids = blockedIds + mutedIds.filter { !blockedIds.contains($0) }
        guard !ids.isEmpty, let users = try? await interactor.fetchUsers(userIds: ids) else { return }
        people = Dictionary(users.map { ($0.userId, $0) }) { first, _ in first }
    }

    func onPrivateChanged(_ isPrivate: Bool) {
        guard isPrivate != self.isPrivate else { return }
        pending = isPrivate
        interactor.playHaptic(option: .selection)
        Task {
            do {
                try await interactor.updatePrivacy(isPrivate: isPrivate)
                interactor.trackEvent(eventName: "WhoSeesView_Privacy_Change", parameters: ["is_private": isPrivate], type: .analytic)
            } catch {
                interactor.trackEvent(eventName: "WhoSeesView_Privacy_Fail", parameters: error.eventParameters, type: .severe)
                router.showAlert(title: String(localized: "Unable to Change Privacy"), error: error)
            }
            if pending == isPrivate { pending = nil }
        }
    }

    func onSeeAsFriendPressed() {
        guard let user = interactor.currentUser else { return }
        interactor.trackEvent(eventName: "WhoSeesView_SeeAsFriend_Press", parameters: nil, type: .analytic)
        router.showSocialProfileView(delegate: SocialProfileDelegate(user: user, isAsFriend: true))
    }

    func onUnmutePressed(_ userId: String) {
        Task {
            do {
                try await interactor.updatePrivateUserSettings { $0.setMuted(false, userId) }
                interactor.trackEvent(eventName: "WhoSeesView_Unmute", parameters: nil, type: .analytic)
                interactor.playHaptic(option: .success)
            } catch {
                interactor.trackEvent(eventName: "WhoSeesView_Unmute_Fail", parameters: error.eventParameters, type: .severe)
                router.showAlert(title: String(localized: "Unable to Unmute"), error: error)
            }
        }
    }

    func onUnblockPressed(_ userId: String) {
        Task {
            do {
                try await interactor.unblockUser(userId: userId)
                interactor.trackEvent(eventName: "WhoSeesView_Unblock", parameters: nil, type: .analytic)
                interactor.playHaptic(option: .success)
            } catch {
                interactor.trackEvent(eventName: "WhoSeesView_Unblock_Fail", parameters: error.eventParameters, type: .severe)
                router.showAlert(title: String(localized: "Unable to Unblock"), error: error)
            }
        }
    }
}

struct WhoSeesView: View {
    @State var presenter: WhoSeesPresenter

    var body: some View {
        PlanPage(title: String(localized: "Who Sees What"), subtitle: "") {
            SegmentPills(options: [false, true], selection: Binding(get: { presenter.isPrivate }, set: { presenter.onPrivateChanged($0) })) { isPrivate in
                Self.title(isPrivate: isPrivate)
            }
            Text(presenter.isPrivate
                 ? "People ask to follow you. Until you accept, they see only your name and picture."
                 : "Anyone can follow you and see your workouts.")
                .plateFont(.detail)
                .foregroundStyle(.inkSecondary)
            PlateGrid {
                PlateCard(
                    title: String(localized: "Followers see"), figure: String(localized: "Workouts"),
                    detail: String(localized: "your records and your streak too")
                ) { EmptyView() }
                PlateCard(
                    title: String(localized: "Nobody ever sees"), figure: String(localized: "Your body"),
                    detail: String(localized: "weight, food, photos and measurements")
                ) { EmptyView() }
            }
            muted
            blocked
        }
        .footActions(foldsBesideTab: true) {
            Button("See It as a Friend Does", systemImage: Symbol.shown, action: presenter.onSeeAsFriendPressed).buttonStyle(.plateQuietWide)
        }
        .task { await presenter.onViewAppear() }
    }

    private static func title(isPrivate: Bool) -> String {
        if isPrivate { return String(localized: "People I Accept") }
        return String(localized: "Anyone")
    }

    @ViewBuilder private var muted: some View {
        if !presenter.mutedIds.isEmpty {
            Text("Muted").plateFont(.title).padding(.top, Spacing.m)
            ForEach(presenter.mutedIds, id: \.self) { userId in
                person(userId, undo: "Unmute") { presenter.onUnmutePressed(userId) }
            }
            Text("You stay friends, and nobody is told. Their notifications still come to your phone.").plateFont(.note).foregroundStyle(.inkSecondary)
        }
    }

    private func person(_ userId: String, undo: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        HStack(spacing: Spacing.m) {
            Text(verbatim: presenter.name(userId)).plateFont(.plateTitle)
            Spacer(minLength: Spacing.s)
            Button(undo, action: action).buttonStyle(.plateQuiet)
        }
        .padding(PlateMetrics.padding)
        .plateSurface()
    }

    @ViewBuilder private var blocked: some View {
        Text("Blocked").plateFont(.title).padding(.top, Spacing.m)
        if presenter.blockedIds.isEmpty {
            Text("Nobody. Block someone from their profile.").plateFont(.detail).foregroundStyle(.inkSecondary)
        }
        ForEach(presenter.blockedIds, id: \.self) { userId in
            person(userId, undo: "Unblock") { presenter.onUnblockPressed(userId) }
        }
        if !presenter.blockedIds.isEmpty {
            Text("They can't find you, and nobody is told.").plateFont(.note).foregroundStyle(.inkSecondary)
        }
    }
}

extension CoreBuilder {
    func whoSeesView(router: AnyRouter) -> some View {
        WhoSeesView(presenter: WhoSeesPresenter(interactor: interactor, router: CoreRouter(router: router, builder: self)))
    }
}

extension CoreRouter {
    func showWhoSeesView() {
        router.showScreen(.push) { router in
            builder.whoSeesView(router: router)
        }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.whoSeesView(router: router)
    }
}
