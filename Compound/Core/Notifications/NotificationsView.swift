//
//  NotificationsView.swift
//  Compound
//
//  Created by Andrew Coyle on 02/10/2025.
//

import SwiftUI

struct NotificationsView: View {

    @State var presenter: NotificationsPresenter

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                if !presenter.incomingFollowRequests.isEmpty { followRequests }
                if presenter.isLoading {
                    LoadingPlates()
                } else if presenter.loadFailed && presenter.activityNotifications.isEmpty {
                    ErrorPlate(
                        title: String(localized: "Unable to Load Notifications"),
                        detail: String(localized: "Check your connection and try again."),
                        onRetry: presenter.onRetryLoadPressed
                    )
                } else if presenter.activityNotifications.isEmpty {
                    empty
                } else {
                    if presenter.loadFailed { OfflineNote(text: String(localized: "This is what loaded last time.")) }
                    groups
                }
            }
            .padding()
        }
        .scrollIndicators(.hidden)
        .background(.canvas)
        .modifier(NewCountFoot(count: presenter.isLoading ? 0 : presenter.newGroups.count, onMarkRead: presenter.onMarkReadPressed))
        .navigationTitle("Notifications")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close) { presenter.onDismissPressed() }
            }
            // The close button owns the leading edge, so settings sit apart from it on the trailing one.
            ToolbarItem(placement: .primaryAction) {
                Button("Notification Settings", systemImage: Symbol.settings) { presenter.onNotificationSettingsPressed() }
                    .labelStyle(.iconOnly)
            }
        }
        .task { await presenter.loadNotifications() }
        .refreshable { await presenter.onPullToRefresh() }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text("No Notifications").plateFont(.title)
            Text("You don't have any notifications yet. When you receive notifications, they'll appear here.")
                .plateFont(.detail)
                .foregroundStyle(.inkSecondary)
        }
        .padding(Spacing.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface(.missing)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Follow requests

    private var followRequests: some View {
        section(String(localized: "Follow Requests")) {
            ForEach(Array(presenter.incomingFollowRequests.enumerated()), id: \.element.id) { index, request in
                VStack(alignment: .leading, spacing: Spacing.s) {
                    UserAvatarView(imageUrl: request.requesterImageUrl, size: PlateMetrics.dayRing)
                        .accessibilityHidden(true)
                    Spacer(minLength: 0)
                    VStack(alignment: .leading, spacing: Spacing.xxs) {
                        Text(verbatim: request.requesterName).plateFont(.plateTitle).lineLimit(2)
                        Text("Wants to follow you").plateFont(.note).foregroundStyle(.inkSecondary)
                    }
                    .accessibilityElement(children: .combine)
                    Button("Accept") { presenter.onAcceptRequestPressed(request) }
                        .buttonStyle(PickStyle(isPicked: true, isWide: true))
                        .accessibilityRemoveTraits(.isSelected)
                    Button("Decline") { presenter.onDeclineRequestPressed(request) }
                        .buttonStyle(PickStyle(isPicked: false, isWide: true, isOnCanvas: false))
                }
                .padding(PlateMetrics.padding)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .plateSurface()
                .settles(index)
            }
        }
    }

    // MARK: - What happened

    @ViewBuilder
    private var groups: some View {
        if !presenter.newGroups.isEmpty {
            section(String(localized: "New")) { plates(presenter.newGroups) }
        }
        if !presenter.earlierGroups.isEmpty {
            section(String(localized: "Earlier")) { plates(presenter.earlierGroups) }
        }
        if presenter.canLoadMore {
            Button("Load more") { presenter.onLoadMorePressed() }
                .buttonStyle(PlateCanvasStyle())
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text(verbatim: title)
                .plateFont(.title)
                .accessibilityAddTraits(.isHeader)
            PlateGrid(content: content)
        }
    }

    private func plates(_ groups: [NotificationGroup]) -> some View {
        ForEach(Array(groups.enumerated()), id: \.element.id) { index, group in
            plate(group).settles(index)
        }
    }

    /// The words are one button, and so one VoiceOver stop reading the title, the time and whether it is
    /// new; Follow Back sits under them rather than inside, so it stays a stop of its own.
    private func plate(_ group: NotificationGroup) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Button {
                presenter.onGroupPressed(group)
            } label: {
                VStack(alignment: .leading, spacing: Spacing.s) {
                    HStack(alignment: .top) {
                        if presenter.loadingNotificationId == group.newest.id {
                            ProgressView().frame(width: PlateMetrics.dayRing, height: PlateMetrics.dayRing)
                        } else {
                            stackedAvatars(group.avatarUrls)
                        }
                        Spacer(minLength: 0)
                        if !group.isRead {
                            Circle().fill(.tint).frame(width: Spacing.s, height: Spacing.s).accessibilityHidden(true)
                        }
                    }
                    Spacer(minLength: 0)
                    VStack(alignment: .leading, spacing: Spacing.xxs) {
                        Text(verbatim: group.groupedTitle ?? activityNotificationTitle(group.newest))
                            .plateFont(.detailStrong)
                            .multilineTextAlignment(.leading)
                        Text(verbatim: group.newest.dateCreated.formatted(.relative(presentation: .named)))
                            .plateFont(.note)
                            .foregroundStyle(.inkSecondary)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .contentShape(.rect)
            }
            .buttonStyle(.platePress)
            .disabled(presenter.loadingNotificationId != nil)
            .accessibilityElement(children: .combine)
            .accessibilityValue(group.isRead ? "" : "Unread")

            if presenter.showsFollowBack(for: group.newest) {
                let state = presenter.followBackState(for: group.newest)
                Button(followTitle(state)) { presenter.onFollowBackPressed(group.newest) }
                    .buttonStyle(PickStyle(isPicked: state == .follow, isWide: true, isOnCanvas: false))
                    // Black here says what to do, not what is picked.
                    .accessibilityRemoveTraits(.isSelected)
                    .accessibilityHint(state == .requested ? "Cancels your follow request" : "")
            }
        }
        .padding(PlateMetrics.padding)
        .frame(maxWidth: .infinity, minHeight: PlateMetrics.height, maxHeight: .infinity, alignment: .topLeading)
        .plateSurface()
        .contextMenu {
            Button("Delete", systemImage: Symbol.delete, role: .destructive) { presenter.onGroupDeleted(group) }
        }
        .accessibilityAction(named: "Delete") { presenter.onGroupDeleted(group) }
    }

    private func followTitle(_ state: FollowState) -> String {
        switch state {
        case .follow: return String(localized: "Follow Back")
        case .following: return String(localized: "Following")
        case .requested: return String(localized: "Requested")
        }
    }

    /// Up to three overlapping avatars, the most recent actor on top. Decorative: the title names them.
    private func stackedAvatars(_ urls: [String?]) -> some View {
        HStack(spacing: -Spacing.m) {
            ForEach(Array(urls.enumerated()), id: \.offset) { index, url in
                UserAvatarView(imageUrl: url, size: PlateMetrics.dayRing)
                    .overlay(Circle().stroke(.surface, lineWidth: PlateMetrics.ring))
                    .zIndex(Double(urls.count - index))
            }
        }
        .accessibilityHidden(true)
    }

    private func activityNotificationTitle(_ notification: ActivityNotificationModel) -> String {
        switch notification.type {
        case .like:
            return String(localized: "\(notification.actorName) liked your workout")
        case .comment:
            return commentOrMentionTitle(notification, mentioned: false)
        case .follow:
            return String(localized: "\(notification.actorName) started following you")
        case .nudge:
            return String(localized: "\(notification.actorName) nudged you to train")
        case .mention:
            return commentOrMentionTitle(notification, mentioned: true)
        case .followAccepted:
            return String(localized: "\(notification.actorName) accepted your follow request")
        case .share:
            return shareTitle(notification)
        case .challengeComplete:
            return challengeCompleteTitle(notification)
        }
    }

    private func commentOrMentionTitle(_ notification: ActivityNotificationModel, mentioned: Bool) -> String {
        guard let preview = notification.commentText?.prefix(60) else {
            return mentioned
                ? String(localized: "\(notification.actorName) mentioned you")
                : String(localized: "\(notification.actorName) commented")
        }
        return mentioned
            ? String(localized: "\(notification.actorName) mentioned you: \"\(preview)\"")
            : String(localized: "\(notification.actorName) commented: \"\(preview)\"")
    }

    private func shareTitle(_ notification: ActivityNotificationModel) -> String {
        guard let commentText = notification.commentText else {
            return String(localized: "\(notification.actorName) shared a workout")
        }
        return String(localized: "\(notification.actorName) shared \(commentText)")
    }

    private func challengeCompleteTitle(_ notification: ActivityNotificationModel) -> String {
        guard let commentText = notification.commentText else {
            return String(localized: "You finished a challenge")
        }
        return String(localized: "You finished \(commentText)")
    }
}

/// How many are new, and the button that says they were read. Gone when none is.
private struct NewCountFoot: ViewModifier {
    let count: Int
    let onMarkRead: () -> Void

    func body(content: Content) -> some View {
        if count > 0 {
            content.footCard(phase: count) {
                FootFigure(figure: count.formatted(), detail: String(localized: "unread")) {
                    Button("Mark as Read", systemImage: Symbol.selected, action: onMarkRead)
                        .buttonStyle(.platePrimary)
                }
            }
        } else {
            content
        }
    }
}

extension CoreBuilder {
    func notificationsView(router: AnyRouter) -> some View {
        NotificationsView(
            presenter: NotificationsPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            )
        )
    }
}

extension CoreRouter {
    func showNotificationsView() {
        router.showScreen(.sheet) { router in
            builder.notificationsView(router: router)
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    RouterView { router in
        builder.notificationsView(router: router)
    }
    
}
