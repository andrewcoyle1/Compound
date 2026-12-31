//
//  CoachView.swift
//  Compound
//
//  The AI coach. Every "Ask Coach" button in the app opens this with the context it was asked
//  from; it checks premium and consent itself, so every way in behaves the same.
//

import SwiftUI

struct CoachDelegate {
    var context: CoachContext = .today
    /// A saved chat to open; `nil` opens today's. Only today's can be asked in.
    var chatId: String?
    /// The coach opened as a sheet closes; one pushed from the chat list goes Back instead.
    var showsCloseButton = true
}

struct CoachView: View {

    @State var presenter: CoachPresenter

    var body: some View {
        Group {
            switch presenter.gate {
            case .premium: premiumGate
            case .consent:
                CoachConsentView(isSaving: presenter.isGivingConsent, onAllow: presenter.onConsentAccepted, onDecline: presenter.onConsentDeclined)
            case .chat: CoachChatView(presenter: presenter)
            }
        }
        .navigationTitle(presenter.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbarContent }
        .onChange(of: presenter.isPremium) { _, isPremium in presenter.onPremiumChanged(isPremium: isPremium) }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    // MARK: - Premium

    private var premiumGate: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.s) {
                Text("Coach Is Part of Premium")
                    .plateFont(.title)
                    .accessibilityAddTraits(.isHeader)
                Text("Ask about your training, nutrition and progress, answered from your own logs.")
                    .plateFont(.body)
                    .foregroundStyle(.inkSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .settles()
        }
        .background(.canvas)
        .footActions {
            Button(presenter.isSubscriberTurnedAway ? "Try Again" : "See Plans") {
                if presenter.isSubscriberTurnedAway { presenter.onTryAgainPressed() } else { presenter.onSeePlansPressed() }
            }
            .buttonStyle(.platePrimaryWide)
        }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        if presenter.delegate.showsCloseButton {
            ToolbarItem(placement: .topBarLeading) {
                Button(role: .close) {
                    presenter.onClosePressed()
                }
            }
        }
        if presenter.gate == .chat && !presenter.isReadOnly {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Chats", systemImage: Symbol.history) { presenter.onChatsPressed() }
            }
        }
    }
}

extension CoreBuilder {
    func coachView(router: AnyRouter, delegate: CoachDelegate) -> some View {
        CoachView(presenter: CoachPresenter(
            interactor: interactor,
            router: CoreRouter(router: router, builder: self),
            delegate: delegate
        ))
    }
}

#Preview("Today") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.coachView(router: router, delegate: CoachDelegate(context: .today))
    }
}

#Preview("An earlier day") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.coachView(router: router, delegate: CoachDelegate(chatId: CoachChat.mocks[0].id))
    }
}
