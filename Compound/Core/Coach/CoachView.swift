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
            case .consent: consentGate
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
        ContentUnavailableView {
            Label("Coach Is Part of Premium", systemImage: Symbol.coach)
        } description: {
            Text("Ask about your training, nutrition and progress, answered from your own logs.")
        } actions: {
            Button {
                if presenter.isSubscriberTurnedAway { presenter.onTryAgainPressed() } else { presenter.onSeePlansPressed() }
            } label: {
                Text(presenter.isSubscriberTurnedAway ? "Try Again" : "See Plans")
                    .foregroundStyle(.onAction)
            }
            .buttonStyle(.borderedProminent)
            .tint(.action)
        }
    }

    // MARK: - Consent

    /// Apple's guideline 5.1.2(i): say what is shared and with whom, and ask, before any of it is.
    private var consentGate: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: Spacing.s) {
                    Image(systemName: Symbol.coach)
                        .iconSize(.large)
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                    Text("Before You Ask")
                        .font(.display)
                    Text("To answer, the coach reads your data in Compound and sends what each question needs to Google's Gemini model, running in the EU through Google Cloud.")
                        .font(.rowDetail)
                        .foregroundStyle(.secondary)
                }
                .listRowBackground(Color.clear)
            }
            Section("What It Reads") {
                Label("Workouts, plans and notes", systemImage: Symbol.workout)
                Label("Meals, foods and nutrition targets", systemImage: Symbol.meal)
                Label("Weight, measurements and goals", systemImage: Symbol.scaleWeight)
                Label("Steps from Apple Health", systemImage: Symbol.steps)
            }
            Section {
                Label("Progress photos", systemImage: Symbol.camera)
                Label("Anything about the people you follow", systemImage: Symbol.friends)
                Label("Activities imported from Strava", systemImage: Symbol.cardio)
            } header: {
                Text("What It Never Reads")
            } footer: {
                Text("Google doesn't use your data to train its models. Your chats are saved so you can come back to them, and you can delete them, or withdraw this permission, from Settings at any time. The coach can make mistakes and isn't medical advice.")
            }
        }
        // A bar rather than `.bottomCTA`, as on the paywall: its scroll-edge effect keeps the rows
        // from showing through "Not Now".
        .safeAreaBar(edge: .bottom) {
            VStack(spacing: Spacing.s) {
                CallToActionButton(isLoading: presenter.isGivingConsent) {
                    presenter.onConsentAccepted()
                } label: {
                    Text("Allow and Continue")
                }
                Button("Not Now") { presenter.onConsentDeclined() }
            }
            .padding(.bottom, Spacing.s)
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
