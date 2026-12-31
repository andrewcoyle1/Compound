//
//  CoachConversation.swift
//  Compound
//
//  What the coach's screen adds to the saved chat: the questions asked here and their answers,
//  until the saved chat has them. The rules are the React Native app's `conversation.ts`.
//

import Foundation

struct CoachConversation: Equatable {

    /// An answer under way. `replaces` is the one it is asked in place of.
    struct Answering: Equatable {
        let run: Int
        let questionId: String
        var text = ""
        var blocks: [CoachBlock] = []
        /// What it is reading.
        var tool: String?
        var replaces: String?
    }

    /// Why a question has no answer.
    enum Unanswered: Equatable {
        case stopped
        case failed(CoachError)
        /// Too many in a minute, so it goes by itself at `until`.
        case waiting(from: Date, until: Date)
        case noSignal
        /// It names something that can't wait for an answer, and was never sent.
        case urgent
    }

    /// What the server refused for, which the screen then asks for.
    enum Gate: Equatable {
        case premium
        case consent
    }

    /// What the screen does about an answer that failed.
    enum Failure: Equatable {
        /// From an answer that was let go of.
        case ignored
        /// The question stays, with why and another go at it.
        case kept
        /// The question goes back in the field.
        case returned(String)
        /// Asking for another answer failed, and the old one is back.
        case oldAnswerKept
        /// The same, for want of permission or a subscription.
        case gated
    }

    /// The day it is about, or an older chat's id.
    private(set) var chatId: String
    /// What has been said here, until the saved chat has it.
    private(set) var turns: [CoachMessage] = []
    /// Answers another was asked in place of, until the saved chat drops them.
    private(set) var hidden: Set<String> = []
    /// The saved chat as it was when the question was asked: the server saves both sides just
    /// before it answers, and both would show.
    private(set) var held: [CoachMessage]?
    private(set) var answering: Answering?
    private(set) var unanswered: [String: Unanswered] = [:]
    private(set) var gate: Gate?
    private(set) var hasAsked = false

    init(chatId: String) {
        self.chatId = chatId
    }

    // MARK: - Asking

    /// `retries` is the unanswered question this is, asked again as the newest.
    mutating func ask(_ question: CoachMessage, run: Int, saved: [CoachMessage], retries: String? = nil) {
        if let retries {
            turns.removeAll { $0.id == retries }
            unanswered[retries] = nil
        }
        turns.append(question)
        held = saved
        hasAsked = true
        answering = Answering(run: run, questionId: question.id)
    }

    /// Shows a question that isn't sent, and why.
    mutating func hold(_ question: CoachMessage, why: Unanswered, retries: String? = nil) {
        if let retries {
            turns.removeAll { $0.id == retries }
            unanswered[retries] = nil
        }
        turns.append(question)
        unanswered[question.id] = why
    }

    /// Takes an unanswered question out of the chat.
    mutating func takeBack(_ id: String) {
        guard unanswered[id] != nil else { return }
        turns.removeAll { $0.id == id }
        unanswered[id] = nil
    }

    /// Asks a question again, for an answer in place of the one it has.
    mutating func askAgain(_ question: CoachMessage, inPlaceOf answerId: String, run: Int, saved: [CoachMessage]) {
        held = saved
        hidden.insert(answerId)
        answering = Answering(run: run, questionId: question.id, replaces: answerId)
    }

    // MARK: - Answering

    /// `run` is the question the event is for. What comes after Stop goes nowhere.
    mutating func receive(_ event: CoachStreamEvent, run: Int, now: Date) {
        guard answering?.run == run else { return }
        switch event {
        case .reading(let tool):
            answering?.tool = tool
        // Something to show means what it was reading is read.
        case .text(let text):
            answering?.tool = nil
            answering?.text += text
        case .block(let block):
            answering?.tool = nil
            answering?.blocks.append(block)
        case .finished(let answer):
            answering = nil
            held = nil
            turns.append(CoachMessage(
                id: answer.messageId, role: .assistant, text: answer.text, createdAt: now,
                blocks: answer.blocks.isEmpty ? nil : answer.blocks
            ))
        }
    }

    /// `why` says more than the error where the app knows more.
    mutating func fail(_ error: CoachError, run: Int, why: Unanswered? = nil) -> Failure {
        guard let answering, answering.run == run else { return .ignored }
        let question = (turns + (held ?? [])).first { $0.id == answering.questionId }?.text ?? ""
        letGo()
        let refusal: Gate? = error == .consentRequired ? .consent : error == .premiumRequired ? .premium : nil
        if let refusal { gate = refusal }
        if answering.replaces != nil { return refusal == nil ? .oldAnswerKept : .gated }
        if refusal != nil {
            turns.removeAll { $0.id == answering.questionId }
            return .returned(question)
        }
        unanswered[answering.questionId] = why ?? .failed(error)
        return .kept
    }

    mutating func stop() {
        guard let answering else { return }
        letGo()
        if answering.replaces == nil { unanswered[answering.questionId] = .stopped }
    }

    mutating func passGate() {
        gate = nil
    }

    /// Drops the answer under way, with the one it would have replaced back in its place.
    private mutating func letGo() {
        if let replaced = answering?.replaces { hidden.remove(replaced) }
        answering = nil
        held = nil
    }

    // MARK: - Showing

    /// The chat on screen. The server saves a question under an id of its own, so once the saved
    /// chat has the answer, the question before it is there too.
    func messages(saved: [CoachMessage]) -> [CoachMessage] {
        let saved = held ?? saved
        let savedIds = Set(saved.map(\.id))
        var unsaved: [CoachMessage] = []
        for turn in turns where !hidden.contains(turn.id) {
            if !savedIds.contains(turn.id) {
                unsaved.append(turn)
            } else if unsaved.last?.role == .user {
                unsaved.removeLast()
            }
        }
        return saved.filter { !hidden.contains($0.id) } + unsaved
    }

    /// The last question and its answer, when the answer can be asked for again: it is the newest
    /// message, with its question right before it.
    static func lastExchange(in messages: [CoachMessage]) -> (question: CoachMessage, answer: CoachMessage)? {
        guard let answer = messages.last, answer.role == .assistant,
              let question = messages.dropLast().last, question.role == .user else { return nil }
        return (question, answer)
    }
}

// MARK: - The chat list

/// A day's chats.
struct CoachChatDay: Identifiable, Equatable {
    let day: String
    let chats: [CoachChat]

    var id: String { day }

    /// Newest day first. A day's own chat comes before any older one from it. A chat saved before
    /// there was one a day has only when it began.
    static func days(of chats: [CoachChat]) -> [CoachChatDay] {
        Dictionary(grouping: chats) { $0.day ?? $0.createdAt.dayKey }
            .map { day, chats in
                CoachChatDay(day: day, chats: chats.sorted {
                    ($0.day == nil) == ($1.day == nil) ? $0.updatedAt > $1.updatedAt : $0.day != nil
                })
            }
            .sorted { $0.day > $1.day }
    }
}
