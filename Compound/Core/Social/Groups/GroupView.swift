//
//  GroupView.swift
//  Compound
//
//  A group on Social, in place of the reader's own bar.
//

import SwiftUI

struct GroupView: View {
    let presenter: SocialPresenter
    let page: GroupPage

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            AdaptiveStack(spacing: Spacing.s) {
                Figure(
                    page.bar.plates.count.formatted(), unit: String(localized: "of \(page.bar.total) workouts"),
                    font: .figureHuge, unitColor: .inkPrimary
                )
                .contentTransition(.numericText())
                Spacer(minLength: 0)
                Text(verbatim: CircleWords.company(page.bar)).plateFont(.note).foregroundStyle(.inkSecondary)
            }
            SharedBarView(bar: page.bar, pickedId: page.picked?.person.id)
            BarFaces(people: page.people, pickedId: page.picked?.person.id, onPick: presenter.onGroupPersonPressed)
        }
        if let card = page.picked {
            CircleNoteCard(
                above: presenter.above(card), title: presenter.title(of: card), detail: presenter.detail(of: card),
                action: card.person.isReader ? nil : { presenter.openGroupPerson(card.person) }
            )
        }
    }
}

/// The name of what is on screen opens the others. Only with a group to go to; without one it is just "Social".
struct GroupMenu: View {
    let presenter: SocialPresenter

    private var picked: Binding<String?> {
        Binding { presenter.group?.id } set: { presenter.onGroupPicked($0) }
    }

    var body: some View {
        Picker("Bar", selection: picked) {
            Text("Your Bar").tag(String?.none)
            ForEach(presenter.groups) { group in
                Text(verbatim: group.name).tag(String?.some(group.id))
            }
        }
        .pickerStyle(.inline)
        if presenter.offersGroup {
            Button("New Group", systemImage: Symbol.add) { presenter.onNewGroupPressed() }
        }
        if let group = presenter.group {
            if presenter.canAskMore(into: group) {
                Button("Ask More People", systemImage: Symbol.addFriend) { presenter.onAskMorePressed(group) }
            }
            Button("Leave \(group.name)", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                presenter.onLeaveGroupPressed(group)
            }
        }
    }
}

#Preview {
    let group = FriendGroup.mocks[0]
    let users = Dictionary(UserModel.mocks.map { ($0.userId, $0) }, uniquingKeysWith: { first, _ in first })
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    return RouterView { router in
        ScrollView {
            GroupView(
                presenter: SocialPresenter(interactor: builder.interactor, router: CoreRouter(router: router, builder: builder)),
                page: GroupPage.make(
                    group: group, weeks: FriendGroup.mockWeeks[group.id] ?? [:], users: users, readerId: "mock_user_123", pickedId: nil
                )
            )
            .padding()
        }
        .background(Color.canvas)
    }
}
