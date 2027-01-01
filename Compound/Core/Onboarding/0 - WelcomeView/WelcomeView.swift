//
//  WelcomeView.swift
//  Compound
//
//  Created by Andrew Coyle on 13/08/2025.
//

import SwiftUI

struct WelcomeDelegate {
    var eventParameters: [String: Any]? {
        nil
    }
}

/// "What first?": four ways in, and a bar with nothing on it yet.
struct WelcomeView: View {

    @State var presenter: WelcomePresenter
    let delegate: WelcomeDelegate

    /// How far an iPad window's own controls reach into the page, which has no navigation bar to clear them.
    @State private var windowControls: CGFloat = 0

    var body: some View {
        PlanPage(title: "", subtitle: "") {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("What first?").plateFont(.figureHuge).minimumScaleFactor(0.5)
                    // Already the largest words on the page. Any larger and one of them breaks in two.
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                    .accessibilityAddTraits(.isHeader)
                Text("No account, no questions. Pick one and go.").plateFont(.title).foregroundStyle(.inkSecondary)
            }
            .padding(.top, windowControls)
            PlateGrid {
                ForEach(FirstLog.allCases, id: \.self) { log in
                    FirstLogPlate(log: log, isPicked: presenter.picked == log) { presenter.onPicked(log) }
                }
            }
            LoadedBar(plates: SetUpProgress(done: []).plates, height: 72)
                .padding(.horizontal, Spacing.xxl)
                .accessibilityHidden(true)
            if presenter.needsSignal {
                OfflineNote(text: String(localized: "The very first start needs a signal for a moment. After that, everything is kept on this phone."))
            }
            policyLinks
        }
        .onGeometryChange(for: CGFloat.self) { $0.containerCornerInsets.topLeading.height } action: { windowControls = $0 }
        .footActions {
            Button { presenter.onStartPressed() } label: {
                if presenter.isWaiting {
                    HStack(spacing: Spacing.s) {
                        ProgressView().tint(.black)
                        if presenter.isOffline { Text("Waiting for a signal") }
                    }
                } else {
                    Label { Text(verbatim: presenter.picked.action) } icon: { Image(systemName: Symbol.nextField) }
                }
            }
            .buttonStyle(.platePrimaryWide)
            .disabled(presenter.isWaiting)
            .accessibilityLabel(
                presenter.isWaiting && presenter.isOffline ? Text("Waiting for a signal") : Text(verbatim: presenter.picked.action)
            )
            .accessibilityIdentifier("GetStartedButton")
            if presenter.canSignIn {
                Button("I Already Have an Account") { presenter.onSignInPressed() }
                    .buttonStyle(PlateCanvasStyle())
                    .accessibilityIdentifier("Welcome.signIn")
            }
        }
        .onAppear {
            presenter.onViewAppear(delegate: delegate)
        }
        .onChange(of: presenter.userId) { old, _ in
            if old == nil { presenter.onUserArrived() }
        }
        .onDisappear {
            presenter.onViewDisappear(delegate: delegate)
        }
    }

    /// Not there until both are published.
    @ViewBuilder
    private var policyLinks: some View {
        if let terms = LegalDocument.termsOfService.url, let privacy = LegalDocument.privacyPolicy.url {
            HStack(spacing: Spacing.s) {
                Link(LegalDocument.termsOfService.title, destination: terms)
                Text(verbatim: "·").accessibilityHidden(true)
                Link(LegalDocument.privacyPolicy.title, destination: privacy)
            }
            .plateFont(.note)
            .foregroundStyle(.inkSecondary)
            .frame(maxWidth: .infinity, minHeight: PlateMetrics.target)
        }
    }
}

private struct FirstLogPlate: View {
    let log: FirstLog
    let isPicked: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: Spacing.xs) {
                Image(systemName: log.symbol)
                    .plateFont(.figureLarge)
                    .frame(maxHeight: .infinity)
                    .accessibilityHidden(true)
                Text(verbatim: log.name).plateFont(.plateTitle)
                Text(verbatim: log.detail).plateFont(.note).foregroundStyle(.inkSecondary)
            }
            .multilineTextAlignment(.center)
            .padding(PlateMetrics.padding)
            .frame(maxWidth: .infinity, minHeight: PlateMetrics.height, maxHeight: .infinity)
            .plateSurface(isRinged: isPicked)
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isPicked ? .isSelected : [])
        .accessibilityIdentifier("Welcome.\(log.rawValue)")
        .sensoryFeedback(.selection, trigger: isPicked) { _, isPicked in isPicked }
    }
}

extension FirstLog {
    var name: String {
        switch self {
        case .workout: return String(localized: "Train")
        case .meal: return String(localized: "Eat")
        case .weight: return String(localized: "Weigh in")
        case .look: return String(localized: "Look around")
        }
    }

    var detail: String {
        switch self {
        case .workout: return String(localized: "Log a set")
        case .meal: return String(localized: "Log a meal")
        case .weight: return String(localized: "One number")
        case .look: return String(localized: "No typing")
        }
    }

    var action: String {
        switch self {
        case .workout: return String(localized: "Start a Workout")
        case .meal: return String(localized: "Log Food")
        case .weight: return String(localized: "Weigh In")
        case .look: return String(localized: "Look Around")
        }
    }

    var symbol: String {
        switch self {
        case .workout: return Symbol.equipment
        case .meal: return Symbol.meal
        case .weight: return Symbol.scaleWeight
        case .look: return Symbol.search
        }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))

    builder.onboardingFlow()
}

extension CoreBuilder {

    func onboardingFlow() -> some View {
        RouterView { router in
            self.welcomeView(router: router)
        }
    }

    func welcomeView(router: AnyRouter, delegate: WelcomeDelegate = WelcomeDelegate()) -> some View {
        WelcomeView(
            presenter: WelcomePresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            delegate: delegate
        )
    }
}
