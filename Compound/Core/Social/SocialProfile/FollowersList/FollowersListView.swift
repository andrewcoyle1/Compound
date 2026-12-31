import SwiftUI

struct FollowersListDelegate {
    let followers: [UserModel]
    /// The screen is reached as "Followers", "Following" and "People you both follow", so the title
    /// travels with the list rather than being hardcoded to one of them.
    var title: String = "Followers"
    /// Set only for the reader's own followers, whose rows can then be removed.
    var canRemoveFollowers: Bool = false
}

struct FollowersListView: View {

    @State var presenter: FollowersListPresenter
    let delegate: FollowersListDelegate

    var body: some View {
        let people = presenter.visibleFollowers(delegate.followers)
        PlanPage(title: delegate.title, subtitle: String(localized: "\(people.count) people")) {
            if people.isEmpty {
                EmptyPlate(
                    title: String(localized: "No One Here Yet"),
                    detail: String(localized: "People will show up here once there are some.")
                )
            }
            PlateGrid {
                ForEach(people) { user in tile(user) }
            }
        }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    private func tile(_ user: UserModel) -> some View {
        PersonTile(
            user: user,
            detail: user.username.map { "@\($0)" } ?? " ",
            state: presenter.showsFollowButton(for: user) ? presenter.followState(for: user) : nil,
            onPerson: { presenter.onUserPressed(user: user) },
            onFollow: { presenter.onFollowButtonPressed(user: user) }
        )
        .overlay(alignment: .topTrailing) {
            if delegate.canRemoveFollowers {
                Menu {
                    Button("Remove", systemImage: Symbol.delete, role: .destructive) { presenter.onRemoveFollowerPressed(user: user) }
                } label: {
                    Image(systemName: Symbol.more)
                        .plateFont(.detailStrong)
                        .foregroundStyle(.inkSecondary)
                        .frame(width: PlateMetrics.target, height: PlateMetrics.target)
                        .contentShape(.rect)
                }
                .accessibilityLabel("More")
            }
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    let delegate = FollowersListDelegate(followers: UserModel.mocks)

    RouterView { router in
        builder.followersListView(router: router, delegate: delegate)
    }
}

extension CoreBuilder {
    func followersListView(router: AnyRouter, delegate: FollowersListDelegate) -> some View {
        FollowersListView(
            presenter: FollowersListPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            delegate: delegate
        )
    }
}

extension CoreRouter {
    func showFollowersList(delegate: FollowersListDelegate) {
        router.showScreen(.push) { router in
            builder.followersListView(router: router, delegate: delegate)
        }
    }
}
