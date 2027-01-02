//
//  CirclePeopleView.swift
//  Compound
//

import SwiftUI

/// Everyone followed, however many: who trained today, who has been quiet, or all of them.
struct CirclePeopleView: View {
    enum Side: CaseIterable, Hashable {
        case today, quiet, everyone

        var title: String {
            switch self {
            case .today: String(localized: "Trained Today")
            case .quiet: String(localized: "Quiet")
            case .everyone: String(localized: "Everyone")
            }
        }
    }

    @State var presenter: SocialPresenter
    @State private var side: Side = .everyone

    var body: some View {
        let friends = presenter.friends
        let shown = friends.filter { member in
            switch side {
            case .today: member.trainedToday
            case .quiet: member.sessionsThisWeek == 0
            case .everyone: true
            }
        }
        PlanPage(
            title: String(localized: "Your People"),
            subtitle: String(localized: "\(friends.count) people")
        ) {
            SegmentPills(options: Side.allCases, selection: $side) { $0.title }
            if shown.isEmpty {
                Text(side == .today ? "No one yet today" : "Everyone has trained this week")
                    .plateFont(.body)
                    .foregroundStyle(.inkSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Spacing.xxl)
            }
            PlateGrid(columns: 3) {
                ForEach(shown) { member in
                    Button { presenter.onPersonPressed(member) } label: { tile(member) }
                        .buttonStyle(.platePress)
                        .accessibilityLabel(spoken(member))
                }
            }
            if presenter.peopleWhoFollowBack > 1 {
                ChoiceRow(
                    title: String(localized: "On your bar: \(presenter.peopleOnBar) people"),
                    detail: barDetail,
                    symbol: Symbol.friends,
                    isPicked: false,
                    action: presenter.onChooseBarPressed
                )
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Find Someone", systemImage: Symbol.search) { presenter.onFindPeoplePressed() }
            }
        }
        .modifier(CheerAllFoot(presenter: presenter, isShown: side == .today))
    }

    private var barDetail: String {
        if presenter.hasChosenBar { return String(localized: "The ones you chose.") }
        if presenter.peopleOnBar >= presenter.peopleWhoFollowBack { return String(localized: "Everyone who follows you back. Choose who.") }
        return String(localized: "You and the ones who trained last. Choose who.")
    }

    private func spoken(_ member: CircleMember) -> String {
        let words = CircleWords.spoken(member)
        return presenter.isMuted(member) ? String(localized: "\(words), muted") : words
    }

    private func tile(_ member: CircleMember) -> some View {
        VStack(spacing: Spacing.s) {
            PersonFace(
                name: member.name,
                imageUrl: member.user.profileImageNameCalculated,
                hue: SharedBar.hue(for: member.id),
                fraction: member.weeklyProgress,
                size: 50
            )
            HStack(spacing: Spacing.xs) {
                Text(verbatim: member.firstName).lineLimit(1).minimumScaleFactor(0.7)
                if presenter.isMuted(member) { Image(systemName: Symbol.mute).accessibilityLabel("Muted") }
            }
            .plateFont(.detailStrong)
        }
        .foregroundStyle(.inkPrimary)
        .padding(.vertical, PlateMetrics.padding)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .plateSurface()
    }
}

/// One cheer for each workout of today that has none from the reader.
private struct CheerAllFoot: ViewModifier {
    let presenter: SocialPresenter
    let isShown: Bool

    func body(content: Content) -> some View {
        let left = isShown ? presenter.uncheeredToday() : []
        if left.isEmpty {
            content
        } else {
            content.footAction(String(localized: "Cheer All \(left.count)"), symbol: Symbol.cheer) {
                presenter.onCheerEveryonePressed(left)
            }
        }
    }
}

extension CoreBuilder {
    func circlePeopleView(router: AnyRouter) -> some View {
        CirclePeopleView(presenter: SocialPresenter(interactor: interactor, router: CoreRouter(router: router, builder: self)))
    }
}

extension CoreRouter {
    func showCirclePeopleView() {
        router.showScreen(.push) { router in builder.circlePeopleView(router: router) }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    return RouterView { builder.circlePeopleView(router: $0) }
}
