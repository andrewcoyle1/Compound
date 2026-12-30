//
//  HealthNotice.swift
//  Compound
//
//  Read and accepted once, before the first number. Logging never needs it. A screen that gives one is
//  built inside `HealthNoticeGate`, so that every way in asks the same.
//

import SwiftUI

@MainActor
protocol HealthNoticeInteractor: GlobalInteractor {
    var currentUser: UserModel? { get }
    func updateHealthConsents(disclaimerVersion: String, privacyVersion: String, acceptedAt: Date) async throws
}

extension CoreInteractor: HealthNoticeInteractor { }

@MainActor
protocol HealthNoticeRouter: GlobalRouter { }

extension CoreRouter: HealthNoticeRouter { }

@Observable
@MainActor
final class HealthNoticePresenter {
    private let interactor: HealthNoticeInteractor
    private let router: HealthNoticeRouter

    var acceptsHealth = false
    var acceptsPrivacy = false
    private(set) var isSaving = false
    /// Held here too: the profile can be a moment behind.
    private var wasAccepted = false

    init(interactor: HealthNoticeInteractor, router: HealthNoticeRouter) {
        self.interactor = interactor
        self.router = router
    }

    /// Nobody signed in has nothing to show a number for.
    var isAccepted: Bool { wasAccepted || interactor.currentUser?.hasAcceptedHealthNotice ?? true }

    var canAccept: Bool { acceptsHealth && acceptsPrivacy && !isSaving }

    func onViewAppear() {
        interactor.trackScreenEvent(event: AnyLoggableEvent(eventName: "HealthNotice_Appear"))
    }

    func onNotNowPressed() {
        router.dismissScreen()
    }

    func onAcceptPressed(now: Date = .now) async {
        guard canAccept else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            try await interactor.updateHealthConsents(
                disclaimerVersion: UserModel.currentHealthDisclaimerVersion,
                privacyVersion: UserModel.currentHealthPrivacyPolicyVersion,
                acceptedAt: now
            )
        } catch {
            interactor.trackEvent(eventName: "consent_health_confirm_fail", parameters: error.eventParameters, type: .severe)
            router.showAlert(title: String(localized: "Unable to Save Consent"), error: error)
            return
        }
        interactor.trackEvent(eventName: "consent_health_confirm_success", parameters: nil, type: .analytic)
        interactor.playHaptic(option: .success)
        wasAccepted = true
    }
}

/// The screen inside it, or the notice while that isn't accepted.
struct HealthNoticeGate<Content: View>: View {
    @State var presenter: HealthNoticePresenter
    @ViewBuilder let content: () -> Content

    var body: some View {
        if presenter.isAccepted {
            content()
        } else {
            HealthNoticeView(presenter: presenter)
        }
    }
}

struct HealthNoticeView: View {
    @Bindable var presenter: HealthNoticePresenter

    var body: some View {
        PlanPage(title: "", subtitle: "") {
            Text("Before the first number").plateFont(.figureLarge).accessibilityAddTraits(.isHeader)
            Text("Logging never needs this. Advice does.").plateFont(.body).foregroundStyle(.inkSecondary)
            VStack(alignment: .leading, spacing: Spacing.m) {
                Text("Compound is not a medical device and does not give medical advice.").plateFont(.plateTitle)
                Text("See a doctor before a new diet or training plan if you are pregnant, ill, hurt or on medication. If your chest hurts or you feel faint, stop and get help.")
                    .plateFont(.detail)
            }
            .padding(Spacing.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .plateSurface()
            accept("I accept the health notice", .healthDisclaimer, isOn: $presenter.acceptsHealth)
                .accessibilityIdentifier("HealthNotice.health")
            accept("I accept the health privacy notice", .consumerHealthPrivacy, isOn: $presenter.acceptsPrivacy)
                .accessibilityIdentifier("HealthNotice.privacy")
        }
        .footActions {
            Button("Accept and Go On", systemImage: Symbol.selected) { Task { await presenter.onAcceptPressed() } }
                .buttonStyle(.platePrimaryWide)
                .disabled(!presenter.canAccept)
                .accessibilityIdentifier("HealthNotice.accept")
            Button("Not Now") { presenter.onNotNowPressed() }
                .buttonStyle(PlateCanvasStyle())
        }
        .onAppear { presenter.onViewAppear() }
    }

    private func accept(_ title: LocalizedStringKey, _ document: LegalDocument, isOn: Binding<Bool>) -> some View {
        HStack(spacing: Spacing.m) {
            Button { isOn.wrappedValue.toggle() } label: {
                HStack(spacing: Spacing.m) {
                    Image(systemName: isOn.wrappedValue ? Symbol.success : Symbol.notDone).plateFont(.title)
                    Text(title).plateFont(.detailStrong).multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, minHeight: PlateMetrics.target, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isOn.wrappedValue ? .isSelected : [])
            .sensoryFeedback(.selection, trigger: isOn.wrappedValue)
            if let url = document.url {
                Link("Read all of it", destination: url)
                    .plateFont(.noteStrong)
                    .underline()
                    .frame(minHeight: PlateMetrics.target)
                    .accessibilityLabel(Text(verbatim: document.title))
            }
        }
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.s)
        .plateSurface()
    }
}

extension CoreBuilder {
    /// `content`, once the health notice is accepted.
    func afterHealthNotice<Content: View>(router: AnyRouter, @ViewBuilder content: @escaping () -> Content) -> some View {
        HealthNoticeGate(
            presenter: HealthNoticePresenter(interactor: interactor, router: CoreRouter(router: router, builder: self)),
            content: content
        )
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        HealthNoticeView(presenter: HealthNoticePresenter(
            interactor: builder.interactor, router: CoreRouter(router: router, builder: builder)
        ))
    }
}
