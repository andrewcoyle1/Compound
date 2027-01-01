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

/// A person: their ring, how steadily they train, and their last workouts. Their numbers are never put
/// beside anyone else's.
struct SocialProfileView: View {

    @State var presenter: SocialProfilePresenter
    let delegate: SocialProfileDelegate

    @Environment(\.ownExerciseMuscles) private var ownExerciseMuscles

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.m) {
                if presenter.isLocked || presenter.isBlocked {
                    closed
                } else {
                    if presenter.isAsFriend {
                        ProgressNote(
                            symbol: Symbol.shown,
                            title: String(localized: "What your followers see"),
                            detail: String(localized: "Your weight, food, photos and measurements are never here.")
                        )
                    }
                    header
                    counts
                    if presenter.showsOwnThings { ownActions }
                    steady
                    if presenter.showsOwnThings, presenter.rackedWorkouts > 0 {
                        YourRack(workouts: presenter.rackedWorkouts, weeks: presenter.bestStreak)
                    }
                    workouts
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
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

    private var hue: Int? { presenter.showsOwnThings ? nil : SharedBar.hue(for: user.userId) }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        if delegate.isPresentedModally {
            ToolbarItem(placement: .topBarLeading) {
                Button(role: .close) { presenter.onDismissPressed() }
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            if presenter.showsOwnThings {
                Button("Settings", systemImage: Symbol.settings) { presenter.onSettingsPressed() }
            } else if !presenter.isOwnProfile {
                Button("More actions", systemImage: Symbol.more) { presenter.onMorePressed() }
            }
        }
    }

    // MARK: - Who it is

    private var header: some View {
        AdaptiveStack(spacing: Spacing.l) {
            PersonFace(name: presenter.name, imageUrl: user.profileImageNameCalculated, hue: hue, fraction: presenter.weekFraction, size: 76)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: presenter.name)
                    .plateFont(.footFigure)
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                    .accessibilityAddTraits(.isHeader)
                if !presenter.subtitle.isEmpty {
                    Text(verbatim: presenter.subtitle).plateFont(.detail).foregroundStyle(.inkSecondary)
                }
            }
        }
    }

    private var counts: some View {
        PlateButtonPair {
            Button("\(presenter.followersCount) followers") { presenter.onFollowersPressed() }
            Button("\(presenter.followingCount) following") { presenter.onFollowingPressed() }
            if !presenter.isOwnProfile, !presenter.mutualFollowers.isEmpty {
                Button("\(presenter.mutualFollowers.count) in common") { presenter.onMutualFollowersPressed() }
            }
        }
        .buttonStyle(PickStyle(isPicked: false, isWide: true))
    }

    private var ownActions: some View {
        PlateGrid {
            LinkPlate(title: String(localized: "Edit Profile"), symbol: Symbol.edit) { presenter.onEditProfilePressed() }
            LinkPlate(title: String(localized: "Share Profile"), symbol: Symbol.share) { Task { await presenter.onShareProfilePressed() } }
            if let goal = presenter.weeklyGoalText {
                LinkPlate(title: goal, symbol: Symbol.goal) { presenter.onWeeklyGoalPressed() }
            }
        }
    }

    // MARK: - How they train

    private var steady: some View {
        let headline = presenter.headline
        return VStack(alignment: .leading, spacing: Spacing.m) {
            Figure(headline.figure, unit: headline.unit, font: .footFigure, unitColor: .inkPrimary)
            TrainingGrid(days: presenter.trainingDays)
        }
        .padding(Spacing.l)
        .plateSurface()
    }

    @ViewBuilder
    private var workouts: some View {
        if presenter.isLoadingSessions, presenter.sessions.isEmpty {
            LoadingPlates(count: 2)
        } else if presenter.loadSessionsFailed {
            ErrorPlate(
                title: String(localized: "Unable to Load Workouts"),
                detail: String(localized: "Check your connection and try again."),
                onRetry: { presenter.onRetryLoadSessionsPressed(delegate: delegate) }
            )
        } else if presenter.sessions.isEmpty {
            Text("Finished workouts show up here.")
                .plateFont(.body)
                .foregroundStyle(.inkSecondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, Spacing.l)
        } else {
            PlateGrid {
                ForEach(presenter.sessions.prefix(30)) { session in
                    if presenter.isAsFriend {
                        plate(session)
                    } else {
                        Button { presenter.onSessionPressed(session) } label: { plate(session) }.buttonStyle(.platePress)
                    }
                }
            }
        }
    }

    private func plate(_ session: WorkoutSessionModel) -> some View {
        let figure = presenter.figure(of: session)
        return ArtPlate(
            title: session.name,
            figure: figure.value,
            unit: figure.unit,
            detail: presenter.when(session),
            imageName: presenter.imageName(of: session),
            focus: ownExerciseMuscles.first(in: session)
        )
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

/// Follow them, or once you do and they follow back, send them something.
private struct ProfileFoot: ViewModifier {
    let presenter: SocialProfilePresenter

    func body(content: Content) -> some View {
        if presenter.showsFollowButton, !presenter.isFollowing {
            content.footActions(foldsBesideTab: true) {
                Button(
                    presenter.followState.title(isPrivate: presenter.user?.isPrivate == true),
                    systemImage: presenter.followState == .requested ? Symbol.selected : Symbol.addFriend
                ) { presenter.onFollowButtonPressed() }
                    .modifier(FollowLook(isAsked: presenter.followState == .requested))
            }
        } else if presenter.canSend {
            content.footActions(foldsBesideTab: true) {
                Menu {
                    ForEach(Array(presenter.sendable.enumerated()), id: \.offset) { _, payload in
                        Button(payload.name) { presenter.onSendPressed(payload) }
                    }
                } label: {
                    Label("Send \(presenter.firstName) a Plan", systemImage: Symbol.sendPlan)
                }
                .menuStyle(.button)
                .buttonStyle(.platePrimaryWide)
            }
        } else {
            content
        }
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

/// The last thirteen weeks, a square to a day and a column to a week, soft orange where they trained.
struct TrainingGrid: View {
    let days: Set<Date>
    var now: Date = .now
    static let weeks = 13

    var body: some View {
        let columns = Self.columns(until: now)
        HStack(spacing: Spacing.xs) {
            ForEach(columns, id: \.first) { week in
                VStack(spacing: Spacing.xs) {
                    ForEach(week, id: \.self) { day in
                        RoundedRectangle(cornerRadius: Radius.s, style: .continuous)
                            .fill(days.contains(day) ? Color.doneMark : .quietFill)
                            .opacity(day > now ? 0 : 1)
                            .aspectRatio(1, contentMode: .fit)
                    }
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Training days")
        .accessibilityValue("\(columns.joined().filter(days.contains).count) in the last \(Self.weeks) weeks")
    }

    /// Oldest week first, each from the calendar's own first day.
    static func columns(until now: Date, calendar: Calendar = .current) -> [[Date]] {
        guard let thisWeek = calendar.dateInterval(of: .weekOfYear, for: now)?.start else { return [] }
        return (0..<weeks).reversed().compactMap { back in
            calendar.date(byAdding: .weekOfYear, value: -back, to: thisWeek)
        }.map { start in
            (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }.map { calendar.startOfDay(for: $0) }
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
