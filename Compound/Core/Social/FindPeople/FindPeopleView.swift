//
//  FindPeopleView.swift
//  Compound
//

import SwiftUI

struct FindPeopleView: View {
    @State var presenter: FindPeoplePresenter

    var body: some View {
        PlanPage(title: String(localized: "Find Someone"), subtitle: String(localized: "by name or @username")) {
            if presenter.search.isSearching { results } else { ideas }
        }
        .footActions(foldsBesideTab: true) {
            SearchFoot(prompt: String(localized: "Name or @username"), text: $presenter.search.query)
        }
        .onChange(of: presenter.search.query) { presenter.search.onQueryChanged() }
        .onAppear { presenter.onAppear() }
        .onFirstTask { await presenter.loadSuggestions() }
    }

    @ViewBuilder
    private var results: some View {
        let search = presenter.search
        if search.failed {
            ErrorPlate(
                title: String(localized: "Couldn’t look any further"),
                detail: String(localized: "Check your connection. People you follow still show."),
                isRetrying: search.isLoading,
                onRetry: { search.onQueryChanged() }
            )
        }
        if !search.results.isEmpty {
            people(search.results)
        } else if search.isLoading {
            LoadingPlates(count: 2, height: PlateMetrics.chartHeight)
        } else if !search.failed {
            EmptyPlate(
                title: String(localized: "No one by that name"),
                detail: String(localized: "They may not be here yet. Send them your code, and you can follow each other."),
                actionTitle: String(localized: "Invite a Friend"),
                action: { presenter.onInvitePressed() }
            )
        }
    }

    @ViewBuilder
    private var ideas: some View {
        PlateGrid {
            AddPlate(title: String(localized: "Invite a Friend"), detail: String(localized: "send your code"), symbol: Symbol.addFriend) {
                presenter.onInvitePressed()
            }
            AddPlate(title: String(localized: "Enter a Code"), detail: String(localized: "a friend sent you one"), symbol: Symbol.inviteCode) {
                presenter.onCodePressed()
            }
        }
        if !presenter.suggestions.isEmpty {
            Text(presenter.hasCommonFriends ? "Trains with people you know" : "People to follow")
                .plateFont(.plateTitle)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, Spacing.s)
            people(presenter.suggestions)
        }
    }

    private func people(_ users: [UserModel]) -> some View {
        PlateGrid {
            ForEach(users) { user in
                PersonTile(
                    user: user,
                    detail: presenter.detail(for: user),
                    state: presenter.followState(for: user),
                    onPerson: { presenter.onPersonPressed(user) },
                    onFollow: { presenter.onFollowPressed(user) }
                )
            }
        }
    }
}

extension CoreBuilder {
    func findPeopleView(router: AnyRouter) -> some View {
        FindPeopleView(presenter: FindPeoplePresenter(interactor: interactor, router: CoreRouter(router: router, builder: self)))
    }
}

extension CoreRouter {
    func showFindPeopleView() {
        router.showScreen(.push) { router in builder.findPeopleView(router: router) }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    return RouterView { builder.findPeopleView(router: $0) }
}
