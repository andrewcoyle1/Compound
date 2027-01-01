//
//  DeleteAccountView.swift
//  Compound
//

import SwiftUI
import StoreKit

struct DeleteAccountView: View {

    @State var presenter: DeleteAccountPresenter

    var body: some View {
        Group {
            if presenter.isDeleted {
                deletedContent
            } else {
                confirmationList
            }
        }
        .navigationTitle("Delete Account")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(presenter.isDeleting || presenter.isDeleted)
        // Pushed inside the Profile sheet. Once the account is gone, swiping the sheet away would
        // leave a signed-out app behind it, so Done is the only way on.
        .interactiveDismissDisabled(presenter.isDeleting || presenter.isDeleted)
        .manageSubscriptionsSheet(isPresented: $presenter.isManageSubscriptionsPresented)
        .onAppear {
            presenter.onViewAppear()
        }
        .onDisappear {
            presenter.onViewDisappear()
        }
    }

    private var confirmationList: some View {
        PlanPage(title: String(localized: "Delete Account"), subtitle: "") {
            Text("This can't be undone").plateFont(.title)
            Text("Your account is closed straight away, and the rest of your data is removed from our servers within 30 days. This cannot be undone.")
                .plateFont(.detail)
                .foregroundStyle(.inkSecondary)
            VStack(alignment: .leading, spacing: Spacing.m) {
                lost("Your profile, username and photos", symbol: Symbol.profile)
                lost("Workouts, mesocycles, exercises and gym profiles", symbol: Symbol.workout)
                lost("Meals, foods and recipes", symbol: Symbol.meal)
                lost("Body measurements, goals and progress photos", symbol: Symbol.measurement)
                lost("Comments, likes and follows", symbol: Symbol.friends)
            }
            .padding(PlateMetrics.padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .plateSurface()
            if presenter.canTakeCopy {
                ChoiceRow(
                    title: String(localized: "Take a copy first"), detail: String(localized: "yours to keep"),
                    symbol: Symbol.spreadsheet, isPicked: false, action: presenter.onTakeCopyPressed
                )
            }
            ChoiceRow(
                title: String(localized: "Manage Subscription"),
                detail: String(localized: "Your subscription is billed by Apple and is not canceled by deleting your account. Cancel it here first if you do not want to be charged again."),
                symbol: "tag", isPicked: false
            ) {
                presenter.onManageSubscriptionPressed()
            }
        }
        .footCard(foldsBesideTab: true) {
            VStack(spacing: Spacing.s) {
                Button("Delete Account", role: .destructive) { presenter.onDeletePressed() }
                    .buttonStyle(.plateQuietWide)
                    .disabled(presenter.isDeleting)
                if presenter.asksToSignInAgain {
                    Text("You'll be asked to sign in again to confirm.")
                        .plateFont(.note)
                        .foregroundStyle(.inkSecondary)
                        .leftOutWhenFolded()
                }
            }
        }
    }

    private func lost(_ what: LocalizedStringKey, symbol: String) -> some View {
        HStack(spacing: Spacing.m) {
            Image(systemName: symbol).plateFont(.plateTitle).symbolColumn().accessibilityHidden(true)
            Text(what).plateFont(.detailStrong)
        }
    }

    private var deletedContent: some View {
        PlanPage(title: String(localized: "Delete Account"), subtitle: "") {
            StageTitle(title: String(localized: "Account Deleted"))
            Text("The rest of your data is removed from our servers within 30 days.")
                .plateFont(.body)
                .foregroundStyle(.inkSecondary)
        }
        .footActions {
            Button("Done") { presenter.onDonePressed() }.buttonStyle(.platePrimaryWide)
        }
    }
}

extension CoreBuilder {
    func deleteAccountView(router: AnyRouter, delegate: DeleteAccountDelegate = DeleteAccountDelegate()) -> some View {
        DeleteAccountView(
            presenter: DeleteAccountPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                delegate: delegate
            )
        )
    }
}

extension CoreRouter {
    func showDeleteAccountView() {
        showDeleteAccountView(delegate: DeleteAccountDelegate())
    }

    func showDeleteAccountView(delegate: DeleteAccountDelegate) {
        router.showScreen(.push) { router in
            builder.deleteAccountView(router: router, delegate: delegate)
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    return RouterView { router in
        builder.deleteAccountView(router: router)
    }
}
