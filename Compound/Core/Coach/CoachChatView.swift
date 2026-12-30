//
//  CoachChatView.swift
//  Compound
//
//  The coach's conversation, once premium and consent are settled: the day's chat, or an earlier
//  one to read.
//

import SwiftUI

struct CoachChatView: View {

    @Bindable var presenter: CoachPresenter
    @State private var position = ScrollPosition(edge: .bottom)
    @State private var isBehind = false
    /// While a finger moves it, the chat stays where it is put.
    @State private var isTouched = false

    /// How far from the end counts as having scrolled up to read.
    private static let behindBy: CGFloat = 80

    var body: some View {
        ScrollView {
            // Not lazy: the end can only be found once everything above it has its height.
            VStack(alignment: .leading, spacing: Spacing.m) {
                messageList
                if let answering = presenter.answering { answer(answering) }
                offers
                Text("Answers come from your logs and can be wrong. Not medical advice.")
                    .font(.label)
                    .foregroundStyle(.tertiary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
            .padding()
        }
        .scrollDismissesKeyboard(.interactively)
        // Opens on the newest and stays there as the answer grows; a short chat starts at the top.
        .defaultScrollAnchor(.bottom, for: .initialOffset)
        .defaultScrollAnchor(.top, for: .alignment)
        .scrollPosition($position)
        // By hand, because a `.sizeChanges` anchor lets go of a chat that starts shorter than the screen.
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            geometry.contentSize.height + geometry.contentInsets.bottom - geometry.containerSize.height
        } action: { _, _ in
            if !isBehind && !isTouched { position.scrollTo(edge: .bottom) }
        }
        // Only a scroll by hand falls behind: a card that has just arrived is taller than the gap
        // for a moment too.
        .onScrollPhaseChange { _, phase, context in
            if phase == .interacting { isTouched = true }
            guard phase == .idle, isTouched else { return }
            isTouched = false
            let geometry = context.geometry
            isBehind = geometry.contentSize.height - geometry.visibleRect.maxY > Self.behindBy
        }
        .onChange(of: presenter.answering?.run) { _, run in
            if run != nil { scrollToLatest() }
        }
        .background(.canvas)
        .safeAreaBar(edge: .bottom) {
            VStack(spacing: Spacing.s) {
                if isBehind { jumpToLatest }
                if presenter.isReadOnly { dayEnded } else { CoachComposer(presenter: presenter) }
            }
            .padding(.horizontal)
            .padding(.vertical, Spacing.s)
        }
    }

    private func scrollToLatest() {
        isBehind = false
        withReducedMotionAnimation(.quick) { position.scrollTo(edge: .bottom) }
    }

    // MARK: - The conversation

    @ViewBuilder
    private var messageList: some View {
        let messages = presenter.messages
        if messages.isEmpty && !presenter.isReadOnly {
            Text("Ask about your training, food and progress. Answers come from what you've logged.")
                .font(.rowDetail)
                .foregroundStyle(.secondary)
        }
        ForEach(messages) { message in
            VStack(alignment: .leading, spacing: Spacing.m) {
                CoachBubble(text: message.text, isUser: message.role == .user)
                blocks(message.blocks ?? [], canAsk: !presenter.isReadOnly)
                if message.id == messages.last?.id && presenter.canAskAgain { answerButtons }
                if let why = presenter.conversation.unanswered[message.id] { unanswered(message, why: why) }
            }
        }
    }

    private func blocks(_ blocks: [CoachBlock], canAsk: Bool) -> some View {
        ForEach(blocks) { block in
            CoachBlockView(
                block: block,
                isPast: presenter.isReadOnly,
                onAsk: canAsk ? { presenter.onQuestionPressed($0) } : nil,
                onAction: { presenter.onActionPressed($0) }
            )
        }
    }

    private func answer(_ answering: CoachConversation.Answering) -> some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            if !answering.text.isEmpty {
                CoachBubble(text: answering.text, isUser: false, isStreaming: true)
            }
            // One question at a time, so the next ones wait for the answer to end.
            blocks(answering.blocks, canAsk: false)
            if answering.tool != nil || answering.text.isEmpty {
                HStack(spacing: Spacing.s) {
                    ProgressView()
                    Text(verbatim: CoachWords.reading(answering.tool))
                        .font(.rowDetail)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var answerButtons: some View {
        HStack(spacing: Spacing.xl) {
            Button("Regenerate", systemImage: Symbol.regenerate) { presenter.onRegeneratePressed() }
            Group {
                Button("Helpful", systemImage: Symbol.helpful) { presenter.onFeedbackPressed(isHelpful: true) }
                Button("Not Helpful", systemImage: Symbol.notHelpful) { presenter.onFeedbackPressed(isHelpful: false) }
            }
            .labelStyle(.iconOnly)
        }
        .font(.rowDetail)
        .buttonStyle(.borderless)
        .frame(minHeight: ControlSize.row)
    }

    /// Why a question has no answer, with another go at it where that could help.
    private func unanswered(_ question: CoachMessage, why: CoachConversation.Unanswered) -> some View {
        AdaptiveStack(horizontalAlignment: .trailing, spacing: Spacing.s) {
            switch why {
            case .stopped: InlineMessage(.info, "Stopped")
            case .failed(let error): InlineMessage(.warning, error.localizedDescription)
            }
            if why.canRetry {
                Button("Retry") { presenter.onRetryPressed(question) }
                    .buttonStyle(.bordered)
                    .disabled(presenter.answering != nil)
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    @ViewBuilder
    private var offers: some View {
        let questions = presenter.suggestedQuestions
        if !questions.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.s) {
                if let title = presenter.delegate.context.title {
                    Text(verbatim: title)
                        .font(.sectionTitle)
                }
                ForEach(questions, id: \.self) { question in
                    CoachQuestionButton(question: question) { presenter.onQuestionPressed(question) }
                }
            }
        }
    }

    // MARK: - The foot

    private var jumpToLatest: some View {
        Button("Jump to Latest", systemImage: Symbol.jumpToLatest) { scrollToLatest() }
            .labelStyle(.iconOnly)
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
    }

    private var dayEnded: some View {
        VStack(spacing: Spacing.s) {
            Text("This day has ended.")
                .font(.label)
                .foregroundStyle(.secondary)
            CallToActionButton(isPrimaryAction: false) {
                presenter.onAskInTodaysChatPressed()
            } label: {
                Text("Ask in Today's Chat")
            }
        }
    }
}

private extension CoachConversation.Unanswered {
    var canRetry: Bool {
        guard case .failed(let error) = self else { return true }
        return error.canRetry
    }
}

/// One side's words.
private struct CoachBubble: View {
    let text: String
    let isUser: Bool
    var isStreaming = false

    var body: some View {
        HStack(spacing: 0) {
            if isUser { Spacer(minLength: Spacing.xxl) }
            Text(isUser ? AttributedString(text) : CoachMarkdown.text(text, isStreaming: isStreaming))
                .font(.rowTitle)
                .textSelection(.enabled)
                .padding(Spacing.m)
                .background(
                    isUser ? Color.tintedSurface(.accentColor) : Color.surface,
                    in: RoundedRectangle(cornerRadius: Radius.l, style: .continuous)
                )
            if !isUser { Spacer(minLength: Spacing.xxl) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isUser ? Text("You: \(text)") : Text("Coach: \(CoachMarkdown.plainText(text))"))
    }
}

/// The field at the foot. While the coach answers, Send is Stop.
private struct CoachComposer: View {

    @Bindable var presenter: CoachPresenter

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            if presenter.conversation.hasNewDay {
                InlineMessage(.info, "A new day has started, so this is today's chat. Your question is still in the field.")
            }
            if let remaining = presenter.remainingText {
                Text(verbatim: remaining)
                    .font(.label)
                    .foregroundStyle(.secondary)
            }
            HStack(alignment: .bottom, spacing: Spacing.s) {
                TextField("Ask your coach", text: $presenter.draft, axis: .vertical)
                    .lineLimit(1...5)
                    .submitLabel(.send)
                    .onSubmit { presenter.onSendPressed() }
                    .padding(.horizontal, Spacing.m)
                    .padding(.vertical, Spacing.s)
                    .frame(minHeight: ControlSize.row)
                    .background(.surface, in: RoundedRectangle(cornerRadius: Radius.l, style: .continuous))
                if presenter.answering == nil {
                    Button("Send", systemImage: Symbol.send) { presenter.onSendPressed() }
                        .disabled(!presenter.canSend)
                } else {
                    Button("Stop", systemImage: Symbol.stop) { presenter.onStopPressed() }
                }
            }
            .labelStyle(CoachRoundButtonLabel())
            .buttonStyle(.borderless)
        }
    }
}

/// The symbol alone, at the size of a row, with its words kept for VoiceOver.
private struct CoachRoundButtonLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        Label(configuration)
            .labelStyle(.iconOnly)
            .iconSize(.large)
            .tapTarget()
    }
}
