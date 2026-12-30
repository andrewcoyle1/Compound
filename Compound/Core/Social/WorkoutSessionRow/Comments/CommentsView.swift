//
//  CommentsView.swift
//  Compound
//
//  Created by Andrew Coyle on 08/03/2026.
//

import SwiftUI

struct CommentsDelegate {
    let session: WorkoutSessionModel
}

struct CommentsView: View {

    @State var presenter: CommentsPresenter
    @FocusState private var isInputFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.m) {
                if presenter.isLoading {
                    LoadingPlates(count: 2)
                } else if presenter.loadFailed {
                    ErrorPlate(
                        title: String(localized: "Unable to Load Comments"),
                        detail: String(localized: "Check your connection and try again."),
                        onRetry: { presenter.onRetryLoadPressed() }
                    )
                } else if presenter.comments.isEmpty {
                    Text("Nothing said yet. A word is enough.")
                        .plateFont(.body)
                        .foregroundStyle(.inkSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, Spacing.xxl)
                } else {
                    ForEach(presenter.comments) { comment in
                        CommentBubble(presenter: presenter, comment: comment)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
            .reducedMotionAnimation(.plate, value: presenter.comments.map(\.id))
        }
        .defaultScrollAnchor(.bottom, for: .sizeChanges)
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .foregroundStyle(.inkPrimary)
        .background(Color.canvas)
        .navigationTitle(Text(verbatim: presenter.session.name))
        .navigationSubtitle(Text(verbatim: presenter.subtitle))
        .navigationBarTitleDisplayMode(.inline)
        .footActions { inputBar }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
        // Reply already means "I'm about to type".
        .onChange(of: presenter.replyingTo?.id) { _, parentId in
            if parentId != nil { isInputFocused = true }
        }
    }

    @ViewBuilder
    private var inputBar: some View {
        if let parent = presenter.replyingTo {
            HStack {
                Text("Replying to \(parent.authorName ?? String(localized: "comment"))")
                    .plateFont(.detail)
                    .foregroundStyle(.inkSecondary)
                Spacer()
                Button("Cancel reply", systemImage: Symbol.close) { presenter.onCancelReplyPressed() }
                    .buttonStyle(PlateRoundStyle(size: PlateMetrics.target, isOnCanvas: true))
            }
        }
        if !presenter.mentionSuggestions.isEmpty {
            chips {
                ForEach(presenter.mentionSuggestions) { candidate in
                    Button(candidate.label) { presenter.onMentionSuggestionPressed(candidate) }
                        .buttonStyle(PickStyle(isPicked: false))
                        .accessibilityLabel("Mention \(candidate.fullName)")
                }
            }
        } else if presenter.offersQuickWords {
            chips {
                ForEach(CommentsPresenter.quickWords, id: \.self) { words in
                    Button(words) { presenter.onQuickWordsPressed(words) }
                        .buttonStyle(PickStyle(isPicked: false))
                        .accessibilityHint("Sends it")
                }
            }
        }
        HStack(alignment: .bottom, spacing: Spacing.s) {
            TextField(presenter.prompt, text: $presenter.commentDraft, axis: .vertical)
                .lineLimit(1...4)
                .plateFont(.body)
                .focused($isInputFocused)
                .padding(.horizontal, Spacing.l)
                .padding(.vertical, Spacing.s)
                .frame(maxWidth: .infinity, minHeight: PlateMetrics.actionWide)
                .plateSurface(radius: PlateMetrics.actionWide / 2)
                .contentShape(.rect)
                .onTapGesture { isInputFocused = true }
            Button("Send comment", systemImage: Symbol.sendUp) { presenter.onSendPressed() }
                .buttonStyle(PlateRoundStyle(size: PlateMetrics.actionWide, isMain: true))
                .disabled(presenter.commentDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    private func chips<Chips: View>(@ViewBuilder _ content: () -> Chips) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: Spacing.s, content: content)
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }
}

/// What someone said: yours on the right in the accent, everyone else's beside their face.
private struct CommentBubble: View {
    let presenter: CommentsPresenter
    let comment: WorkoutSessionComment

    private static let face: CGFloat = 36
    private static let corner: CGFloat = 20
    private static let tail: CGFloat = 6

    var body: some View {
        let isOwn = presenter.isOwnComment(comment)
        VStack(alignment: isOwn ? .trailing : .leading, spacing: Spacing.xs) {
            HStack(alignment: .bottom, spacing: Spacing.s) {
                if isOwn {
                    Spacer(minLength: Spacing.xxl)
                } else {
                    PersonFace(
                        name: comment.authorName ?? "?",
                        imageUrl: comment.authorImageUrl,
                        hue: SharedBar.hue(for: comment.authorId),
                        size: Self.face
                    )
                }
                bubble(isOwn: isOwn).contextMenu { menu(isOwn: isOwn) }
                if !isOwn { Spacer(minLength: Spacing.xl) }
            }
            if isOwn, presenter.isLatestOwn(comment) {
                HStack(spacing: Spacing.m) {
                    Text(verbatim: CircleWords.ago(comment.dateCreated)).plateFont(.note).foregroundStyle(.inkSecondary)
                    Button("Take It Back") { presenter.onDeletePressed(comment) }
                        .plateFont(.detailStrong)
                        .buttonStyle(.plain)
                        .frame(minHeight: PlateMetrics.target)
                }
            }
        }
        .padding(.leading, presenter.isReply(comment) ? Self.face : 0)
        .frame(maxWidth: .infinity, alignment: isOwn ? .trailing : .leading)
    }

    private func bubble(isOwn: Bool) -> some View {
        let likes = comment.likedByUserIds.count
        return VStack(alignment: .leading, spacing: Spacing.xxs) {
            if !isOwn {
                Text(verbatim: "\(comment.authorName ?? String(localized: "Unknown")), \(CircleWords.ago(comment.dateCreated))")
                    .plateFont(.note)
                    .foregroundStyle(.inkSecondary)
            }
            Text(presenter.attributedText(for: comment)).plateFont(.body)
            if likes > 0 {
                Label { Text(verbatim: likes.formatted()) } icon: { Image(systemName: Symbol.cheerOn) }
                    .plateFont(.noteStrong)
                    .foregroundStyle(isOwn ? Color.onAccent : .inkSecondary)
                    .accessibilityLabel(likes == 1 ? String(localized: "1 like") : String(localized: "\(likes) likes"))
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(isOwn ? Color.onAccent : .inkPrimary)
        .padding(.horizontal, PlateMetrics.padding)
        .padding(.vertical, Spacing.s)
        .background(isOwn ? Color.accentColor : .surface, in: shape(isOwn: isOwn))
        .contentShape(shape(isOwn: isOwn))
        .accessibilityElement(children: .combine)
        .accessibilityActions { menu(isOwn: isOwn) }
    }

    /// The corner nearest whoever said it is the small one.
    private func shape(isOwn: Bool) -> UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: Self.corner,
            bottomLeadingRadius: isOwn ? Self.corner : Self.tail,
            bottomTrailingRadius: isOwn ? Self.tail : Self.corner,
            topTrailingRadius: Self.corner,
            style: .continuous
        )
    }

    @ViewBuilder
    private func menu(isOwn: Bool) -> some View {
        Button(presenter.isLikedByReader(comment) ? "Unlike comment" : "Like comment", systemImage: Symbol.cheer) {
            presenter.onLikePressed(comment)
        }
        Button("Reply", systemImage: Symbol.reply) { presenter.onReplyPressed(comment) }
        if isOwn {
            Button("Take It Back", systemImage: Symbol.undo, role: .destructive) { presenter.onDeletePressed(comment) }
        } else {
            Button("Report", systemImage: Symbol.report) { presenter.onReportPressed(comment) }
        }
    }
}

// MARK: - Previews

/// The shipped mock comments all sit on `session-1`, which is the *oldest* mock session, so a
/// preview built straight from `DevPreview` renders the empty state. These previews register a
/// comments service scoped to the session actually being shown.
@MainActor
private func commentsPreviewContainer(
    comments: [WorkoutSessionComment]?,
    delay: Double = 0.0,
    showError: Bool = false
) -> DependencyContainer {
    let container = DevPreview.shared.container()
    container.register(
        CommentsManager.self,
        service: CommentsManager(
            service: MockCommentsService(comments: comments, delay: delay, showError: showError)
        )
    )
    return container
}

#Preview("Comments") {
    let session = WorkoutSessionModel.mock
    let container = commentsPreviewContainer(comments: WorkoutSessionComment.mocks(sessionId: session.id))
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))

    RouterView { router in
        builder.commentsView(router: router, delegate: CommentsDelegate(session: session))
    }
}

#Preview("Empty") {
    let session = WorkoutSessionModel.mock
    let container = commentsPreviewContainer(comments: [])
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))

    RouterView { router in
        builder.commentsView(router: router, delegate: CommentsDelegate(session: session))
    }
}

#Preview("Loading") {
    let session = WorkoutSessionModel.mock
    let container = commentsPreviewContainer(
        comments: WorkoutSessionComment.mocks(sessionId: session.id),
        delay: 60
    )
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))

    RouterView { router in
        builder.commentsView(router: router, delegate: CommentsDelegate(session: session))
    }
}

#Preview("Load Failed") {
    let session = WorkoutSessionModel.mock
    let container = commentsPreviewContainer(comments: nil, showError: true)
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))

    RouterView { router in
        builder.commentsView(router: router, delegate: CommentsDelegate(session: session))
    }
}

#Preview("Draft Typed") {
    let session = WorkoutSessionModel.mock
    let comments = WorkoutSessionComment.mocks(sessionId: session.id)
    let container = commentsPreviewContainer(comments: comments)
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)

    RouterView { router in
        CommentsView(
            presenter: CommentsPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: builder),
                delegate: CommentsDelegate(session: session)
            )
            .withPreviewState(comments: comments, draft: "Nice work — what did that top single feel like?")
        )
    }
}

#Preview("Long List") {
    let session = WorkoutSessionModel.mock
    let container = commentsPreviewContainer(comments: WorkoutSessionComment.manyMocks(sessionId: session.id))
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))

    RouterView { router in
        builder.commentsView(router: router, delegate: CommentsDelegate(session: session))
    }
}

extension CoreBuilder {
    func commentsView(router: AnyRouter, delegate: CommentsDelegate) -> some View {
        CommentsView(
            presenter: CommentsPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                delegate: delegate
            )
        )
    }
}
