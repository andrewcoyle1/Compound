//
//  WhoSeesView.swift
//  Compound
//
//  Who sees your workouts, what nobody ever sees, and the people you blocked, on one page.
//

import SwiftUI

@MainActor
protocol WhoSeesInteractor: GlobalInteractor {
    var currentUser: UserModel? { get }
    func updatePrivacy(isPrivate: Bool) async throws
    func fetchUsers(userIds: [String]) async throws -> [UserModel]
    func unblockUser(userId: String) async throws
}

extension CoreInteractor: WhoSeesInteractor { }

@MainActor
protocol WhoSeesRouter: GlobalRouter { }

extension CoreRouter: WhoSeesRouter { }

@Observable
@MainActor
class WhoSeesPresenter {
    private let interactor: WhoSeesInteractor
    private let router: WhoSeesRouter

    private var pending: Bool?
    /// The names of the people blocked, once they load. Offline they stay without one.
    private(set) var people: [String: UserModel] = [:]

    init(interactor: WhoSeesInteractor, router: WhoSeesRouter) {
        self.interactor = interactor
        self.router = router
    }

    var isPrivate: Bool { pending ?? interactor.currentUser?.isPrivate ?? false }

    var blockedIds: [String] { interactor.currentUser?.blockedUserIds ?? [] }

    func name(_ userId: String) -> String {
        people[userId]?.commonNameCalculated ?? String(localized: "Someone you blocked")
    }

    func onViewAppear() async {
        interactor.trackEvent(eventName: "WhoSeesView_Appear", parameters: nil, type: .analytic)
        guard !blockedIds.isEmpty, let users = try? await interactor.fetchUsers(userIds: blockedIds) else { return }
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
                 ? "People ask to follow you. Until you accept, they see only your name and counts."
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
            blocked
        }
        .task { await presenter.onViewAppear() }
    }

    private static func title(isPrivate: Bool) -> String {
        if isPrivate { return String(localized: "People I Accept") }
        return String(localized: "Anyone")
    }

    @ViewBuilder private var blocked: some View {
        Text("Blocked").plateFont(.title).padding(.top, Spacing.m)
        if presenter.blockedIds.isEmpty {
            Text("Nobody. Block someone from their profile.").plateFont(.detail).foregroundStyle(.inkSecondary)
        }
        ForEach(presenter.blockedIds, id: \.self) { userId in
            HStack(spacing: Spacing.m) {
                Text(verbatim: presenter.name(userId)).plateFont(.plateTitle)
                Spacer(minLength: Spacing.s)
                Button("Unblock") { presenter.onUnblockPressed(userId) }.buttonStyle(.plateQuiet)
            }
            .padding(PlateMetrics.padding)
            .plateSurface()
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
