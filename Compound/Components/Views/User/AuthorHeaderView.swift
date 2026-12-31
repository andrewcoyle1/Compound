//
//  AuthorHeader.swift
//  Compound
//
//  Created by Andrew Coyle on 08/03/2026.
//

import SwiftUI

struct AuthorHeaderDelegate {
    let author: UserModel
    let date: Date
}

struct AuthorHeaderView: View {

    @State var presenter: AuthorHeaderPresenter
    let delegate: AuthorHeaderDelegate

    var body: some View {
        HStack(spacing: Spacing.m) {
            PersonFace(
                name: delegate.author.commonNameCalculated ?? delegate.author.fullNameCalculated ?? "",
                imageUrl: delegate.author.profileImageNameCalculated,
                hue: SharedBar.hue(for: delegate.author.userId),
                size: ControlSize.row
            )
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                // The handle drops under the name once both no longer fit on one line.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Spacing.xs) { nameAndHandle }
                    VStack(alignment: .leading, spacing: Spacing.xxs) { nameAndHandle }
                }
                Text(delegate.date.formatted(date: .abbreviated, time: .shortened))
                    .plateFont(.note)
                    .foregroundStyle(.inkSecondary)
            }
        }
        .anyButton {
            presenter.onUserPressed(author: delegate.author)
        }
        .accessibilityHint("Opens their profile")
    }

    @ViewBuilder
    private var nameAndHandle: some View {
        if let name = delegate.author.fullNameCalculated {
            Text(name)
                .plateFont(.detailStrong)
        }
        UsernameLabel(username: delegate.author.username)
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    let delegate = AuthorHeaderDelegate(author: .mock, date: .now)

    RouterView { router in
        builder.authorHeaderView(router: router, delegate: delegate)
    }
}

extension CoreBuilder {
    func authorHeaderView(router: AnyRouter, delegate: AuthorHeaderDelegate) -> some View {
        AuthorHeaderView(
            presenter: AuthorHeaderPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            delegate: delegate
        )
    }
}
