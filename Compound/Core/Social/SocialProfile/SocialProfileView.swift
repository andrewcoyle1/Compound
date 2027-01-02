import SwiftUI

struct SocialProfileDelegate {
    let user: UserModel
    /// The profile button's full-screen cover, which needs its own close button.
    var isPresentedModally = false
    /// The reader's own, as a follower sees it.
    var isAsFriend = false
    var eventParameters: [String: Any]? {
        nil
    }
}

/// A person. The reader's own opens on their plates, and a friend's on their last workout. Their numbers are never
/// put beside anyone else's.
struct SocialProfileView: View {

    @State var presenter: SocialProfilePresenter
    let delegate: SocialProfileDelegate

    private static let friendFace: CGFloat = 34
    private static let mostFaces = 4

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.s) {
                if presenter.isLocked || presenter.isBlocked {
                    closed.padding(.horizontal, Spacing.l)
                } else {
                    ProfileHero(presenter: presenter, user: user, hue: hue)
                    Group {
                        if presenter.isGuest, !presenter.sessions.isEmpty { account }
                        if presenter.awayUntil != nil { away }
                        weeks
                        if presenter.showsOwnThings { friends }
                    }
                    .padding(.horizontal, Spacing.l)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, Spacing.l)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .foregroundStyle(.inkPrimary)
        .background(Color.canvas)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbarContent }
        .modifier(ProfileFoot(presenter: presenter))
        .onAppear { presenter.onViewAppear(delegate: delegate) }
        .onDisappear { presenter.onViewDisappear(delegate: delegate) }
    }

    private var user: UserModel { presenter.user ?? delegate.user }

    private var hue: Int? { presenter.isOwnProfile ? nil : SharedBar.hue(for: user.userId) }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        if delegate.isPresentedModally {
            ToolbarItem(placement: .topBarLeading) {
                Button(role: .close) { presenter.onDismissPressed() }
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            if presenter.showsOwnThings {
                // A toolbar shows only the picture of a label, whatever its style, so these are set side by side.
                Button { presenter.onSettingsPressed() } label: {
                    HStack(spacing: Spacing.xs) {
                        Image(systemName: Symbol.settings).accessibilityHidden(true)
                        Text("Settings")
                    }
                }
            } else if !presenter.isOwnProfile {
                Button("More actions", systemImage: Symbol.more) { presenter.onMorePressed() }
            }
        }
    }

    // MARK: - What to know first

    private var account: some View {
        VStack(spacing: Spacing.m) {
            HStack(alignment: .top, spacing: Spacing.m) {
                TodayLinkSymbol(symbol: Symbol.profile)
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text("No account yet").plateFont(.plateTitle)
                    Text("Without one, you can’t get these \(presenter.sessions.count) workouts back on another device.")
                        .plateFont(.note)
                        .foregroundStyle(.inkSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
            // One orange button at a time.
            if presenter.mainAction == .keepWithAccount {
                keep.buttonStyle(.platePrimaryWide)
            } else {
                keep.buttonStyle(.plateQuietWide)
            }
        }
        .padding(PlateMetrics.padding)
        .plateSurface()
    }

    private var keep: some View {
        Button("Keep Them With an Account") { presenter.onKeepWithAccountPressed() }
    }

    @ViewBuilder
    private var away: some View {
        if presenter.showsOwnThings {
            TodayLinkPlate(title: String(localized: "On a break"), detail: presenter.breakDetail) {
                presenter.onBreakPressed()
            } leading: {
                TodayLinkSymbol(symbol: Symbol.away)
            }
        } else {
            ProgressNote(symbol: Symbol.away, title: String(localized: "On a break"), detail: presenter.breakDetail)
        }
    }

    // MARK: - How they train

    @ViewBuilder
    private var weeks: some View {
        if !presenter.isOwnProfile, !presenter.hasLoadedSessions {
            if presenter.loadSessionsFailed {
                ErrorPlate(
                    title: String(localized: "Unable to Load Workouts"),
                    detail: String(localized: "Check your connection and try again."),
                    onRetry: { presenter.onRetryLoadSessionsPressed(delegate: delegate) }
                )
            } else {
                LoadingPlates(count: 2)
            }
        } else {
            let weeks = presenter.weeks
            if weeks.contains(where: { !$0.sessions.isEmpty }) {
                TrainingWeeksPlate(
                    weeks: weeks,
                    streak: presenter.streak,
                    weeksCounted: presenter.weeksCounted,
                    picked: presenter.picked(in: weeks),
                    onPick: { presenter.onWeekPicked($0) },
                    onOpen: { presenter.onWeekOpened($0) }
                )
            }
        }
    }

    // MARK: - Friends

    @ViewBuilder
    private var friends: some View {
        let faces = presenter.friendFaces
        AdaptiveStack(spacing: Spacing.m) {
            // The reader's own two lists. Nobody's are counted, and nobody else's are shown.
            Menu {
                Button("Followers") { presenter.onFollowersPressed() }
                Button("Following") { presenter.onFollowingPressed() }
            } label: {
                HStack(spacing: Spacing.m) {
                    if faces.isEmpty {
                        TodayLinkSymbol(symbol: Symbol.friends)
                        Text("Your friends go here").plateFont(.plateTitle).multilineTextAlignment(.leading)
                    } else {
                        FaceStack(faces: faces, size: Self.friendFace, most: Self.mostFaces)
                        Text("Friends").plateFont(.plateTitle)
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, minHeight: PlateMetrics.target, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            Button("Invite", systemImage: Symbol.addFriend) { presenter.onInvitePressed() }
                .buttonStyle(PickStyle(isPicked: false, isOnCanvas: false))
        }
        .padding(PlateMetrics.padding)
        .plateSurface()
        TodayLinkPlate(title: String(localized: "What friends see"), detail: String(localized: "Workouts, never weight or food")) {
            presenter.onWhatFriendsSeePressed()
        } leading: {
            TodayLinkSymbol(symbol: Symbol.shown)
        }
    }

    // MARK: - Private, or blocked

    private var closed: some View {
        VStack(spacing: Spacing.s) {
            PersonFace(name: presenter.name, imageUrl: user.profileImageNameCalculated, hue: hue, size: 124)
            Text(verbatim: presenter.name).plateFont(.footFigure).accessibilityAddTraits(.isHeader)
            if !presenter.subtitle.isEmpty {
                Text(verbatim: presenter.subtitle).plateFont(.body).foregroundStyle(.inkSecondary)
            }
            if presenter.isBlocked {
                Label("You have blocked this account", systemImage: Symbol.block)
                    .plateFont(.detailStrong)
                    .foregroundStyle(.inkSecondary)
                    .padding(.top, Spacing.m)
            } else {
                Label("\(presenter.firstName) says yes to each follower", systemImage: Symbol.locked)
                    .plateFont(.detailStrong)
                    .foregroundStyle(.inkSecondary)
                    .padding(.vertical, Spacing.m)
                if let friend = presenter.friendWhoFollows {
                    ProgressNote(
                        symbol: Symbol.friends,
                        title: String(localized: "\(friend) follows \(presenter.firstName) too"),
                        detail: String(localized: "That is all you can see for now.")
                    )
                }
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, Spacing.xxl)
    }
}

/// The one thing to do: follow them, and once you do, cheer their last workout or send them something. On the reader's
/// own it is the first workout.
private struct ProfileFoot: ViewModifier {
    let presenter: SocialProfilePresenter

    func body(content: Content) -> some View {
        if presenter.isAsFriend {
            content.footActions { AsFriendBar { presenter.onDismissPressed() } }
        } else if presenter.mainAction == .startFirstWorkout {
            content.footAction(String(localized: "Start First Workout"), symbol: Symbol.start) { presenter.onStartFirstWorkoutPressed() }
        } else if presenter.showsFollowButton, !presenter.isFollowing {
            content.footActions(foldsBesideTab: true) {
                Button(
                    presenter.followState.title(isPrivate: presenter.user?.isPrivate == true),
                    systemImage: presenter.followState == .requested ? Symbol.selected : Symbol.addFriend
                ) { presenter.onFollowButtonPressed() }
                    .modifier(FollowLook(isAsked: presenter.followState == .requested))
            }
        } else if let cheer = presenter.cheer {
            content.footActions(foldsBesideTab: true) {
                HStack(spacing: Spacing.s) {
                    CheerButton(workout: cheer, firstName: presenter.firstName)
                    if presenter.canSend {
                        send.buttonStyle(PlateRoundStyle(size: PlateMetrics.actionWide)).leftOutWhenFolded()
                    }
                }
            }
        } else if presenter.canSend {
            content.footActions(foldsBesideTab: true) { send.buttonStyle(.platePrimaryWide) }
        } else {
            content
        }
    }

    private var send: some View {
        Menu {
            ForEach(Array(presenter.sendable.enumerated()), id: \.offset) { _, payload in
                Button(payload.name) { presenter.onSendPressed(payload) }
            }
        } label: {
            Label("Send \(presenter.firstName) a Plan", systemImage: Symbol.sendPlan)
        }
        .menuStyle(.button)
    }
}

/// Says that this is the reader's own page with a friend's eyes, and ends it.
private struct AsFriendBar: View {
    let onDone: () -> Void

    var body: some View {
        AdaptiveStack(spacing: Spacing.m) {
            VStack(alignment: .leading, spacing: 0) {
                Text("What your friends see").plateFont(.plateTitle)
                Text("No weight, food or photos").plateFont(.note).foregroundStyle(PlateSurface.picked.softInk)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            Button("Done", action: onDone).buttonStyle(PickStyle(isPicked: false))
        }
        .padding(PlateMetrics.padding)
        .plateSurface(.picked)
    }
}

private struct FollowLook: ViewModifier {
    let isAsked: Bool

    func body(content: Content) -> some View {
        if isAsked {
            content.buttonStyle(.plateDoneWide).accessibilityHint("Takes your request back")
        } else {
            content.buttonStyle(.platePrimaryWide)
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    let delegate = SocialProfileDelegate(user: .mock)
    
    return RouterView { router in
        builder.socialProfileView(router: router, delegate: delegate)
    }
}

extension CoreBuilder {
    
    func socialProfileView(router: AnyRouter, delegate: SocialProfileDelegate) -> some View {
        SocialProfileView(
            presenter: SocialProfilePresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            delegate: delegate
        )
    }
    
}

extension CoreRouter {
    
    func showSocialProfileView(delegate: SocialProfileDelegate) {
        router.showScreen(.push) { router in
            builder.socialProfileView(router: router, delegate: delegate)
        }
    }

    /// The tabs' profile button: the reader's own profile, zooming out of the button.
    func showProfileViewZoom(transitionId: String?, namespace: Namespace.ID) {
        guard let user = builder.interactor.currentUser else { return }
        router.showScreenWithZoomTransition(
            .fullScreenCover,
            transitionID: transitionId,
            namespace: namespace) { router in
                builder.socialProfileView(router: router, delegate: SocialProfileDelegate(user: user, isPresentedModally: true))
            }
    }

}
