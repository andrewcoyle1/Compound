//
//  CoachChatsView.swift
//  Compound
//
//  The coach's saved chats by day, and the permission behind them. Reached from the coach and
//  from Settings; withdrawing the permission deletes every chat.
//

import SwiftUI

struct CoachChatsDelegate {
    /// What a chat opened from here is about, when the list was opened from the coach.
    var context: CoachContext = .today
}

@Observable
@MainActor
class CoachChatsPresenter {

    let interactor: CoachInteractor
    let router: CoachRouter
    let delegate: CoachChatsDelegate
    private(set) var isWithdrawing = false

    init(interactor: CoachInteractor, router: CoachRouter, delegate: CoachChatsDelegate) {
        self.interactor = interactor
        self.router = router
        self.delegate = delegate
    }

    var days: [CoachChatDay] { CoachChatDay.days(of: interactor.coachChats) }

    func title(of day: CoachChatDay) -> String {
        Date(dayKey: day.day)?.formatted(date: .long, time: .omitted) ?? day.day
    }

    /// What it was opened from, where that says what it is about.
    func symbol(of chat: CoachChat) -> String {
        switch chat.contextKind.flatMap(CoachContext.Kind.init(rawValue:)) {
        case .weightTrend: return Symbol.scaleWeight
        case .exercise, .session, .muscleGroup, .mesocycle: return Symbol.workout
        case .nutritionDay: return Symbol.meal
        case .expenditure: return Symbol.expenditure
        case .checkIn, .weeklyReview: return Symbol.week
        case .today, nil: return Symbol.question
        }
    }

    var hasConsented: Bool { interactor.coachHasConsented }

    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear)
    }

    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear)
    }

    func onChatPressed(_ chat: CoachChat) {
        interactor.trackEvent(event: Event.chatPressed)
        // One from before there was a chat a day is about what it was opened from.
        let ownKind = chat.day == nil ? chat.contextKind : nil
        let kind = ownKind.flatMap(CoachContext.Kind.init(rawValue:)) ?? delegate.context.kind
        router.showCoachChatView(delegate: CoachDelegate(context: CoachContext(kind: kind), chatId: chat.id, showsCloseButton: false))
    }

    func onDelete(_ chat: CoachChat) {
        interactor.trackEvent(event: Event.deleteStart)
        Task {
            do {
                try await interactor.coachDeleteChat(id: chat.id)
                interactor.trackEvent(event: Event.deleteSuccess)
            } catch {
                interactor.trackEvent(event: Event.deleteFail(error: error))
                router.showFailure(String(localized: "Unable to Delete Chat"), error: error)
            }
        }
    }

    func onWithdrawPressed() {
        router.showConfirmationDialog(
            title: String(localized: "Withdraw Permission?"),
            subtitle: String(localized: "The coach stops reading your data and every chat is deleted."),
            buttons: {
                AnyView(VStack {
                    Button("Withdraw and Delete Chats", role: .destructive) { self.onWithdrawConfirmed() }
                    Button("Cancel", role: .cancel) { }
                })
            }
        )
    }

    func onWithdrawConfirmed() {
        isWithdrawing = true
        interactor.trackEvent(event: Event.withdrawStart)
        Task {
            defer { isWithdrawing = false }
            do {
                try await interactor.coachWithdrawConsent()
                interactor.trackEvent(event: Event.withdrawSuccess)
                interactor.playHaptic(option: .success)
            } catch {
                interactor.trackEvent(event: Event.withdrawFail(error: error))
                router.showFailure(String(localized: "Unable to Withdraw Permission"), error: error)
            }
        }
    }

    enum Event: LoggableEvent {
        case onAppear
        case onDisappear
        case chatPressed
        case deleteStart
        case deleteSuccess
        case deleteFail(error: Error)
        case withdrawStart
        case withdrawSuccess
        case withdrawFail(error: Error)

        var eventName: String {
            switch self {
            case .onAppear: return "CoachChatsView_Appear"
            case .onDisappear: return "CoachChatsView_Disappear"
            case .chatPressed: return "CoachChatsView_Chat_Press"
            case .deleteStart: return "CoachChatsView_DeleteChat_Start"
            case .deleteSuccess: return "CoachChatsView_DeleteChat_Success"
            case .deleteFail: return "CoachChatsView_DeleteChat_Fail"
            case .withdrawStart: return "CoachChatsView_Withdraw_Start"
            case .withdrawSuccess: return "CoachChatsView_Withdraw_Success"
            case .withdrawFail: return "CoachChatsView_Withdraw_Fail"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .deleteFail(let error), .withdrawFail(let error): return error.eventParameters
            default: return nil
            }
        }

        var type: LogType {
            switch self {
            case .withdrawFail: return .severe
            case .deleteFail: return .warning
            default: return .analytic
            }
        }
    }
}

struct CoachChatsView: View {

    @State var presenter: CoachChatsPresenter

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                if chats.isEmpty {
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        Text("No Chats Yet").plateFont(.title)
                        Text("Your conversations with the coach appear here.").plateFont(.detail).foregroundStyle(.inkSecondary)
                    }
                    .padding(Spacing.l)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .plateSurface(.missing)
                } else {
                    Text("Touch and hold to delete")
                        .plateFont(.detail)
                        .foregroundStyle(.inkSecondary)
                        .accessibilityHidden(true)
                    PlateGrid {
                        ForEach(Array(chats.enumerated()), id: \.element.chat.id) { index, item in
                            plate(item.chat, day: item.day).settles(index)
                        }
                    }
                }
                if presenter.hasConsented { permission }
            }
            .padding()
        }
        .background(.canvas)
        .navigationTitle("Your Chats")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    private var chats: [(chat: CoachChat, day: String)] {
        presenter.days.flatMap { day in day.chats.map { ($0, presenter.title(of: day)) } }
    }

    private func plate(_ chat: CoachChat, day: String) -> some View {
        ChoicePlate(title: chat.title, detail: day, symbol: presenter.symbol(of: chat), isPicked: false) {
            presenter.onChatPressed(chat)
        }
        .contextMenu {
            Button("Delete", systemImage: Symbol.delete, role: .destructive) { presenter.onDelete(chat) }
        }
        .accessibilityAction(named: "Delete") { presenter.onDelete(chat) }
    }

    private var permission: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text("The coach can read your logs").plateFont(.plateTitle)
                Text("The coach reads your workouts, nutrition, body data and steps to answer, through Google's Gemini model in the EU. It never reads progress photos, people you follow, or Strava activities.")
                    .plateFont(.note)
                    .foregroundStyle(.inkSecondary)
            }
            Button("Withdraw Permission and Delete Chats", role: .destructive) { presenter.onWithdrawPressed() }
                .buttonStyle(.plateQuietWide)
                .disabled(presenter.isWithdrawing)
        }
        .padding(Spacing.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface()
    }
}

extension CoreBuilder {
    func coachChatsView(router: AnyRouter, delegate: CoachChatsDelegate) -> some View {
        CoachChatsView(presenter: CoachChatsPresenter(
            interactor: interactor,
            router: CoreRouter(router: router, builder: self),
            delegate: delegate
        ))
    }
}

extension CoreRouter {
    func showCoachChatsView(delegate: CoachChatsDelegate) {
        router.showScreen(.push) { router in
            builder.coachChatsView(router: router, delegate: delegate)
        }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.coachChatsView(router: router, delegate: CoachChatsDelegate())
    }
}
