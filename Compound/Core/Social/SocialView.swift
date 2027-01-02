import SwiftUI

struct SocialDelegate {
    var eventParameters: [String: Any]? {
        nil
    }
}

/// The bar you load with your friends, whose last workout is on the card, and one thing to do about it.
struct SocialView: View {

    @State var presenter: SocialPresenter
    /// Starts today's workout from the foot, as the card on Training does.
    @State var today: TodaysWorkoutCardPresenter
    let delegate: SocialDelegate

    private let profileTransitionId: String = "profile_button_transition"
    @Namespace private var namespace

    @Environment(\.ownExerciseMuscles) private var ownExerciseMuscles

    var body: some View {
        let page = presenter.page()
        let group = presenter.groupPage()
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                if presenter.asksWhoSees {
                    WhoSeesCard { presenter.onWhoSeesPicked(isPrivate: $0) }
                }
                if presenter.needsUsername {
                    UsernameBannerView { presenter.onPickUsernamePressed() }
                }
                if let group {
                    GroupView(presenter: presenter, page: group)
                } else if let page, !presenter.isFeedLoading {
                    top(page)
                    card(page)
                    extras(page)
                } else {
                    LoadingPlates(count: 2, height: PlateMetrics.chartHeight)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
            .reducedMotionAnimation(.plate, value: group.map { $0.group.id + ($0.picked?.person.id ?? "") } ?? page?.phase)
        }
        .scrollIndicators(.hidden)
        .foregroundStyle(.inkPrimary)
        .background(Color.canvas)
        .navigationTitle(Text(verbatim: presenter.pageTitle))
        .modifier(GroupTitleMenu(presenter: presenter))
        .toolbar { toolbarContent(page) }
        .footCard(phase: group.map { "group-" + ($0.picked?.person.id ?? "") } ?? page?.phase, foldsBesideTab: true) {
            if let group {
                groupFoot(group)
            } else if let page, !presenter.isFeedLoading { foot(page) }
        }
        .onAppear { presenter.onViewAppear(delegate: delegate) }
        .onDisappear { presenter.onViewDisappear(delegate: delegate) }
        // A push tap about a session — see `DeepLink.post()`.
        .onNotificationReceived(name: Constants.openWorkoutSession) { notification in
            presenter.onOpenWorkoutSessionNotificationReceived(notification)
        }
        .onNotificationReceived(name: Constants.openFriendsItem) { presenter.onOpenFriendsItemReceived($0) }
        // A follow-request push tap — see `DeepLink.post()`.
        .onNotificationReceived(name: Constants.openNotifications) { _ in presenter.onPushNotificationsPressed() }
        .onNotificationReceived(name: Constants.acceptInvite) { presenter.onAcceptInviteNotificationReceived($0) }
        .task {
            await presenter.loadStatuses()
            await presenter.loadNotifications()
            await presenter.loadChallenges()
            await presenter.loadGroups()
        }
    }

    // MARK: - The bar

    private func top(_ page: SocialPage) -> some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            if !page.bar.people.isEmpty {
                AdaptiveStack(spacing: Spacing.s) {
                    Figure(
                        page.bar.plates.count.formatted(),
                        unit: String(localized: "of \(page.bar.total) workouts"),
                        font: .figureHuge,
                        unitColor: .inkPrimary
                    )
                    .contentTransition(.numericText())
                    Spacer(minLength: 0)
                    Text(verbatim: company(page))
                        .plateFont(.note)
                        .foregroundStyle(.inkSecondary)
                }
                SharedBarView(bar: page.bar, pickedId: page.pickedId)
            }
            if case .alone = page.stage {
                // The reader's own face is drawn large under this instead.
            } else {
                FaceRow(
                    members: page.members,
                    bar: page.bar,
                    pickedId: page.pickedId,
                    onPick: { presenter.onFacePressed($0) },
                    onInvite: page.members.count < SharedBar.mostPeople && !page.bar.isFull ? { presenter.onInvitePressed() } : nil
                )
            }
        }
    }

    private func company(_ page: SocialPage) -> String {
        if case .newWeek = page.stage { return String(localized: "a new week") }
        return CircleWords.company(page.bar)
    }

    // MARK: - The card

    @ViewBuilder
    private func card(_ page: SocialPage) -> some View {
        switch page.stage {
        case .workout(let member, let workout):
            let cheers = presenter.cheers(for: workout, on: page.bar)
            CircleWorkoutCard(
                when: CircleWords.ago(workout.session.endedAt ?? workout.session.dateCreated),
                place: presenter.place(of: workout, by: member),
                name: workout.session.name,
                detail: presenter.detail(of: workout),
                record: workout.personalRecords.first.map { "\($0.exerciseName), \($0.detail)" },
                imageName: presenter.imageName(of: workout),
                focus: ownExerciseMuscles.first(in: workout.session),
                cheerFaces: cheers.faces,
                cheers: cheers.text,
                action: { workout.onWorkoutPressed() }
            )
        case .quiet(let member, let lastTrained):
            CircleNoteCard(
                above: lastTrained.map { String(localized: "last trained \(CircleWords.day($0))") },
                title: String(localized: "A quiet week so far"),
                detail: member.isCurrentUser
                    ? String(localized: "Your goal is \(member.weeklyGoal) workouts.")
                    : String(localized: "\(member.weeklyGoal) workouts is \(member.firstName)’s own goal."),
                action: { presenter.onPersonPressed(member) },
                extra: { MissingPlates(count: member.weeklyGoal) }
            )
        case .away(let member, let back):
            awayCard(member, back: back)
        case .full:
            CircleNoteCard(
                title: String(localized: "The Bar Is Full"),
                detail: String(localized: "Everyone hit their own goal."),
                extra: {
                    Image(systemName: Symbol.selected)
                        .plateFont(.footFigure)
                        .frame(width: PlateMetrics.ringSize, height: PlateMetrics.ringSize)
                        .foregroundStyle(.black)
                        .background(Color.doneMark, in: .circle)
                        .accessibilityHidden(true)
                }
            )
        case .newWeek(let last):
            CircleNoteCard(
                above: String(localized: "Last week"),
                title: String(localized: "\(last.plates.count) of \(last.total), together"),
                detail: String(localized: "The first workout puts the first plate on."),
                extra: { SharedBarView(bar: last, height: 72) }
            )
        case .alone(let mine):
            aloneCard(mine)
        }
    }

    private func awayCard(_ member: CircleMember, back: Date) -> some View {
        CircleNoteCard(
            above: String(localized: "until \(CircleWords.date(back))"),
            title: member.isCurrentUser ? String(localized: "You’re on a break") : String(localized: "\(member.firstName) is taking a break"),
            detail: member.isCurrentUser
                ? String(localized: "Your plates are off the bar, nobody can nudge you, and your streak waits. You can still cheer.")
                : String(localized: "\(member.firstName)’s plates are off the bar, so nobody has to lift them. The streak waits."),
            action: member.isCurrentUser ? nil : { presenter.onPersonPressed(member) }
        )
    }

    @ViewBuilder
    private func aloneCard(_ mine: CircleMember) -> some View {
        if presenter.waitsForFollowBack {
            ProgressNote(
                symbol: Symbol.friends,
                title: String(localized: "No one follows you back yet"),
                detail: String(localized: "A friend joins your bar once you follow each other.")
            )
        }
        LoadItWithSomeone(name: mine.firstName, imageUrl: mine.user.profileImageNameCalculated, fraction: mine.weeklyProgress)
    }

    // MARK: - Under it

    @ViewBuilder
    private func extras(_ page: SocialPage) -> some View {
        if presenter.showsWeeklyGoalPrompt {
            Button { presenter.onSetWeeklyGoalPressed() } label: {
                ProgressNote(
                    symbol: Symbol.goal,
                    title: String(localized: "Pick your own goal"),
                    detail: String(localized: "It is \(CircleWeek.defaultGoal) workouts a week until you do.")
                )
            }
            .buttonStyle(.platePress)
        }
        if presenter.showsChallengesSection {
            PlateGrid {
                ForEach(presenter.groupInvitations) { group in
                    PlateCard(
                        title: group.name, detail: presenter.askedBy(group.ownerId),
                        action: { presenter.onGroupInvitationPressed(group) }
                    )
                }
                ForEach(presenter.invitations) { challenge in
                    PlateCard(
                        title: challenge.title, detail: presenter.askedBy(challenge.ownerId),
                        action: { presenter.onInvitationPressed(challenge) }
                    )
                }
                ForEach(presenter.challengeCards) { card in
                    PlateCard(
                        title: card.challenge.title,
                        figure: card.done.formatted(),
                        unit: String(localized: "of \(card.challenge.targetSessions)"),
                        detail: String(localized: "\(card.daysLeft) days left"),
                        action: { presenter.onChallengePressed(card) }
                    )
                }
                AddPlate(title: String(localized: "New Challenge"), symbol: Symbol.challenge) { presenter.onCreateChallengePressed() }
                if presenter.offersGroup {
                    AddPlate(title: String(localized: "New Group"), symbol: Symbol.friends) { presenter.onNewGroupPressed() }
                }
            }
        }
        PlateGrid {
            if !presenter.friends.isEmpty {
                LinkPlate(title: String(localized: "Your People"), symbol: Symbol.friends) { presenter.onEveryonePressed() }
            }
            if presenter.offersBreak {
                LinkPlate(title: String(localized: "Take a Break"), symbol: Symbol.away) { presenter.onTakeBreakPressed() }
            }
        }
    }

    // MARK: - The foot

    @ViewBuilder
    private func groupFoot(_ page: GroupPage) -> some View {
        if let card = page.picked, let offer = presenter.followOffer(for: card) {
            Button(offer.title, systemImage: Symbol.addFriend) { presenter.onFollowPressed(offer.user) }
                .buttonStyle(.plateQuietWide)
        } else {
            StartTodayButton(today: today)
        }
    }

    @ViewBuilder
    private func foot(_ page: SocialPage) -> some View {
        switch page.stage {
        case .workout(let member, let workout):
            if member.isCurrentUser {
                HStack(spacing: Spacing.s) {
                    mine(workout)
                    Button("Comments", systemImage: Symbol.comment) { workout.onCommentButtonPressed() }
                        .buttonStyle(PlateRoundStyle(size: PlateMetrics.actionWide))
                        .leftOutWhenFolded()
                }
            } else {
                CheerFoot(workout: workout, firstName: member.firstName)
            }
        case .quiet(let member, _):
            if member.isCurrentUser || !member.followsBack {
                StartTodayButton(today: today)
            } else {
                Button(member.canNudge ? String(localized: "Nudge \(member.firstName)") : String(localized: "Nudged Today"), systemImage: Symbol.nudge) {
                    presenter.onNudgePressed(member)
                }
                .buttonStyle(.platePrimaryWide)
                .disabled(!member.canNudge)
                .accessibilityIdentifier("Social.nudge")
            }
        case .away(let member, _):
            awayFoot(member)
        case .full:
            let left = presenter.uncheered(on: page)
            if left.isEmpty {
                StartTodayButton(today: today)
            } else {
                Button("Cheer Everyone", systemImage: Symbol.cheer) { presenter.onCheerEveryonePressed(left) }
                    .buttonStyle(.platePrimaryWide)
            }
        case .newWeek:
            StartTodayButton(today: today)
        case .alone:
            HStack(spacing: Spacing.s) {
                Button("Invite a Friend", systemImage: Symbol.addFriend) { presenter.onInvitePressed() }
                    .buttonStyle(.platePrimaryWide)
                Button("Enter a Code", systemImage: Symbol.inviteCode) { presenter.onEnterInviteCodePressed() }
                    .buttonStyle(PlateRoundStyle(size: PlateMetrics.actionWide))
                    .leftOutWhenFolded()
                Button("Find Someone", systemImage: Symbol.search) { presenter.onFindPeoplePressed() }
                    .buttonStyle(PlateRoundStyle(size: PlateMetrics.actionWide))
                    .leftOutWhenFolded()
            }
        }
    }

    @ViewBuilder
    private func awayFoot(_ member: CircleMember) -> some View {
        if member.isCurrentUser {
            Button("I’m Back", systemImage: Symbol.backFromBreak) { presenter.onBackPressed() }
                .buttonStyle(.platePrimaryWide)
                .accessibilityIdentifier("Social.back")
        } else if let workout = presenter.lastCard(of: member) {
            if workout.isLiked {
                Button("Cheered", systemImage: Symbol.selected) { workout.onLikeButtonPressed() }
                    .buttonStyle(.plateDoneWide)
                    .accessibilityHint("Takes your cheer back")
            } else {
                Button("Cheer \(member.firstName) On", systemImage: Symbol.cheer) { workout.onLikeButtonPressed() }
                    .buttonStyle(.plateQuietWide)
            }
        } else {
            StartTodayButton(today: today)
        }
    }

    /// The reader's own card: train, or once today is done, show it to someone.
    @ViewBuilder
    private func mine(_ workout: WorkoutSessionRowPresenter) -> some View {
        if Calendar.current.isDateInToday(workout.session.dateCreated) {
            Button("Share It", systemImage: Symbol.share) { presenter.onSharePressed(workout) }
                .buttonStyle(.platePrimaryWide)
        } else {
            StartTodayButton(today: today)
        }
    }

    @ToolbarContentBuilder
    private func toolbarContent(_ page: SocialPage?) -> some ToolbarContent {
        // With nobody else on the bar, the foot has it.
        if page?.isAlone != true || presenter.isFeedLoading {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Find Someone", systemImage: Symbol.search) { presenter.onFindPeoplePressed() }
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                presenter.onPushNotificationsPressed()
            } label: {
                Image(systemName: Symbol.notifications)
            }
            .accessibilityLabel("Notifications")
            .badge(presenter.bellBadgeCount)
        }
        ToolbarItem(placement: .topBarTrailing) {
            ProfileButton(
                action: {
                    presenter.onProfilePressed(transitionId: profileTransitionId, namespace: namespace)
                },
                imageUrl: presenter.userImageUrl
            )
            .matchedTransitionSource(id: profileTransitionId, in: namespace)
        }
    }
}

/// Nothing to switch to, and no menu, until there is a group. The large inline title never opens a menu,
/// so with one the title is the plain inline kind, which draws its own chevron.
private struct GroupTitleMenu: ViewModifier {
    let presenter: SocialPresenter

    func body(content: Content) -> some View {
        if presenter.groups.isEmpty {
            content.toolbarTitleDisplayMode(.inlineLarge)
        } else {
            content
                .toolbarTitleDisplayMode(.inline)
                .toolbarTitleMenu { GroupMenu(presenter: presenter) }
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    let delegate = SocialDelegate()
    
    return RouterView { router in
        builder.socialView(router: router, delegate: delegate)
    }
}

extension CoreBuilder {

    func socialView(router: AnyRouter, delegate: SocialDelegate) -> some View {
        let coreRouter = CoreRouter(router: router, builder: self)
        return SocialView(
            presenter: SocialPresenter(interactor: interactor, router: coreRouter),
            today: TodaysWorkoutCardPresenter(interactor: interactor, router: coreRouter),
            delegate: delegate
        )
    }

}
