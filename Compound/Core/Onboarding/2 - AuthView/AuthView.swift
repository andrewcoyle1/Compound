//
//  AuthView.swift
//  Compound
//
//  Created by Andrew Coyle on 03/10/2025.
//

import SwiftUI

struct AuthDelegate {
    /// From the first screen, rather than from inside the app.
    var isWelcome = false
}

/// An account, once there is something to lose.
struct AuthView: View {

    @State var presenter: AuthPresenter

    var body: some View {
        PlanPage(title: "", subtitle: "") {
            if presenter.isWelcome || presenter.workouts.isEmpty {
                Text(presenter.isWelcome ? "Welcome back" : "Keep it safe").plateFont(.figureHuge).minimumScaleFactor(0.5)
                    // Already the largest words on the page. Any larger and one of them breaks in two.
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                    .accessibilityAddTraits(.isHeader)
                Text("Sign in to back up your training and nutrition, and to sync them across your devices.")
                    .plateFont(.title)
                    .foregroundStyle(.inkSecondary)
            } else {
                atRisk
            }
        }
        .footActions {
            VStack(spacing: Spacing.s) {
                SignInWithAppleButtonView { presenter.onSignInApplePressed() }
                    .accessibilityIdentifier("Auth.apple")
                SignInWithGoogleButtonView { presenter.onSignInGooglePressed() }
                Text("You can hide your email. We never post to your Apple or Google account.")
                    .plateFont(.note)
                    .foregroundStyle(.inkSecondary)
                    .multilineTextAlignment(.center)
                Text("New accounts are private: people see your workouts once you accept them. You can change this in Settings.")
                    .plateFont(.note)
                    .foregroundStyle(.inkSecondary)
                    .multilineTextAlignment(.center)
                tsAndCsSection
            }
            .frame(maxWidth: 408)
            .frame(maxWidth: .infinity)
        }
        .onAppear { presenter.onViewAppear() }
        .onDisappear {
            presenter.onViewDisappear()
            presenter.cleanUp()
        }
    }

    @ViewBuilder
    private var atRisk: some View {
        let workouts = presenter.workouts
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(verbatim: workouts.count.formatted()).plateFont(.hero)
            Text(workouts.count == 1 ? "workout only this device can open" : "workouts only this device can open").plateFont(.title)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        Text("Lose this device and you can't get them back. We also delete them if you don't open Compound for a year. An account keeps them, and nothing else changes.")
            .plateFont(.body)
            .foregroundStyle(.inkSecondary)
        ForEach(workouts.prefix(2), id: \.id) { workout in
            HStack {
                Text(verbatim: workout.name).plateFont(.plateTitle)
                Spacer(minLength: Spacing.s)
                Text(workout.dateCreated, format: .dateTime.weekday(.wide)).plateFont(.detail).foregroundStyle(.inkSecondary)
            }
            .padding(PlateMetrics.padding)
            .plateSurface()
            .accessibilityElement(children: .combine)
        }
    }

    /// Nobody can agree to what isn't published.
    @ViewBuilder
    private var tsAndCsSection: some View {
        if let agreement = LegalDocument.agreement() {
            Text(agreement)
                .plateFont(.note)
                .foregroundStyle(.inkSecondary)
                .multilineTextAlignment(.center)
        }
    }
}

extension CoreBuilder {
    func authView(router: AnyRouter, delegate: AuthDelegate = AuthDelegate()) -> some View {
        AuthView(
            presenter: AuthPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                delegate: delegate
            )
        )
    }
}

extension CoreRouter {
    func showAuthView() {
        showAuthView(delegate: AuthDelegate())
    }

    func showAuthView(delegate: AuthDelegate) {
        router.showScreen(.push) { router in
            builder.authView(router: router, delegate: delegate)
        }
    }
}

#Preview("First screen") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.authView(router: router, delegate: AuthDelegate(isWelcome: true))
    }
}

#Preview("In the app") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.authView(router: router)
    }
}
