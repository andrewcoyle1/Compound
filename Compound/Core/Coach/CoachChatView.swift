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
                if let pause = presenter.pause {
                    CoachPausePlates(
                        pause: pause, question: presenter.pausedQuestion ?? "", untilMidnight: presenter.untilMidnight,
                        figures: presenter.figuresNow, day: presenter.chatDayName
                    ) { presenter.onFiguresPressed($0) }
                }
                if let left = presenter.fewLeft { CoachFewLeftPlate(left: left) }
                if let kept = presenter.kept { CoachKeptPlates(presenter: presenter, kept: kept) }
                offers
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
        .footActions {
            if isBehind { jumpToLatest }
            CoachFoot(presenter: presenter)
        }
        .onChange(of: presenter.pause) { scrollToLatest() }
    }

    private func scrollToLatest() {
        isBehind = false
        withReducedMotionAnimation(.quick) { position.scrollTo(edge: .bottom) }
    }

    // MARK: - The conversation

    @ViewBuilder
    private var messageList: some View {
        let messages = presenter.messages
        if messages.isEmpty && !presenter.isReadOnly && presenter.kept == nil {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("Ask about your training, food or progress")
                    .plateFont(.title)
                    .accessibilityAddTraits(.isHeader)
                Text("Answers come from what you've logged.")
                    .plateFont(.body)
                    .foregroundStyle(.inkSecondary)
            }
            .padding(.bottom, Spacing.s)
        }
        ForEach(messages) { message in
            VStack(alignment: .leading, spacing: Spacing.m) {
                // Out of messages, the question is on the plate that says it is safe.
                if !(presenter.pause == .outForToday && message.id == messages.last?.id) {
                    CoachBubble(text: message.text, isUser: message.role == .user)
                }
                blocks(message.blocks ?? [], canAsk: !presenter.isReadOnly)
                if message.id == messages.last?.id && presenter.canAskAgain { answerButtons }
                if let why = presenter.conversation.unanswered[message.id], message.id != messages.last?.id || presenter.pause == nil {
                    unanswered(message, why: why)
                }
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
                    MarkLoader()
                    Text(verbatim: CoachWords.reading(answering.tool))
                        .plateFont(.detail)
                        .foregroundStyle(.inkSecondary)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var answerButtons: some View {
        HStack(spacing: Spacing.s) {
            Button("Regenerate", systemImage: Symbol.regenerate) { presenter.onRegeneratePressed() }
            Group {
                Button("Helpful", systemImage: Symbol.helpful) { presenter.onFeedbackPressed(isHelpful: true) }
                Button("Not Helpful", systemImage: Symbol.notHelpful) { presenter.onFeedbackPressed(isHelpful: false) }
            }
            .labelStyle(.iconOnly)
        }
        .buttonStyle(PickStyle(isPicked: false))
    }

    /// Why a question has no answer, with another go at it where that could help.
    private func unanswered(_ question: CoachMessage, why: CoachConversation.Unanswered) -> some View {
        AdaptiveStack(horizontalAlignment: .trailing, spacing: Spacing.s) {
            switch why {
            case .stopped: InlineMessage(.info, "Stopped")
            case .failed(let error): InlineMessage(.warning, error.localizedDescription)
            // One of these is always the last question's, and has its own plates.
            case .waiting, .noSignal, .urgent: EmptyView()
            }
            if why.canRetry {
                Button("Retry") { presenter.onRetryPressed(question) }
                    .buttonStyle(PickStyle(isPicked: false))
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
                        .plateFont(.title)
                        .accessibilityAddTraits(.isHeader)
                }
                PlateGrid {
                    ForEach(Array(questions.enumerated()), id: \.element) { index, question in
                        CoachQuestionPlate(question: question, symbol: presenter.delegate.context.symbol(ofQuestion: index)) {
                            presenter.onQuestionPressed(question)
                        }
                        .settles(index)
                    }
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
                .plateFont(.body)
                .textSelection(.enabled)
                .padding(.horizontal, isUser ? Spacing.l : Spacing.xs)
                .padding(.vertical, isUser ? Spacing.m : 0)
                .background {
                    // The answer has none: it reads as the page's own words.
                    if isUser { RoundedRectangle(cornerRadius: Radius.xl, style: .continuous).fill(.quietFill) }
                }
            if !isUser { Spacer(minLength: 0) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isUser ? Text("You: \(text)") : Text("Coach: \(CoachMarkdown.plainText(text))"))
    }
}

/// A question to begin with, by what it is about.
private struct CoachQuestionPlate: View {
    let question: String
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: Spacing.m) {
                Image(systemName: symbol)
                    .plateFont(.plateTitle)
                    .frame(width: PlateMetrics.dayRing, height: PlateMetrics.dayRing)
                    .background(.quietFill, in: .circle)
                    .accessibilityHidden(true)
                Spacer(minLength: 0)
                Text(verbatim: question)
                    .plateFont(.plateTitle)
                    .multilineTextAlignment(.leading)
            }
            .padding(PlateMetrics.padding)
            .frame(maxWidth: .infinity, minHeight: PlateMetrics.height, maxHeight: .infinity, alignment: .topLeading)
            .plateSurface()
        }
        .buttonStyle(.platePress)
    }
}

private extension CoachContext {
    /// Today's questions are about training, food and the goal, in that order.
    func symbol(ofQuestion index: Int) -> String {
        guard kind == .today else { return Symbol.question }
        let symbols = [Symbol.workout, Symbol.meal, Symbol.goal]
        return symbols.indices.contains(index) ? symbols[index] : Symbol.question
    }
}
