import SwiftUI

struct IntegrationsDelegate {
    
}

struct IntegrationsView: View {
    
    @State var presenter: IntegrationsPresenter
    let delegate: IntegrationsDelegate
    
    var body: some View {
        PlanPage(title: String(localized: "Connections"), subtitle: "") {
            strava
            if presenter.stravaIsConnected { uploads }
        }
        .onAppear {
            presenter.onViewAppear()
        }
        .onDisappear {
            presenter.onViewDisappear()
        }
    }

    private var strava: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            HStack(spacing: Spacing.m) {
                Image(systemName: Symbol.cardio).plateFont(.title).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text("Strava").plateFont(.title)
                    Text(verbatim: presenter.stravaSubtitle).plateFont(.detail).foregroundStyle(.inkSecondary)
                }
                Spacer(minLength: 0)
                if presenter.isConnectingStrava { ProgressView() }
            }
            .accessibilityElement(children: .combine)
            Text("Your finished workouts go up with their sets. Nothing is read from Strava.")
                .plateFont(.note)
                .foregroundStyle(.inkSecondary)
            if presenter.stravaIsConnected {
                Button("Disconnect Strava", role: .destructive) { presenter.onStravaDisconnectPressed() }
                    .buttonStyle(.plateQuiet)
                    .disabled(presenter.isDisconnectingStrava)
            } else {
                Button("Connect") { presenter.onStravaConnectPressed() }
                    .buttonStyle(.platePrimary)
                    .disabled(presenter.isConnectingStrava)
            }
        }
        .padding(PlateMetrics.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface()
    }

    @ViewBuilder private var uploads: some View {
        if presenter.backfillCount > 0 {
            ChoiceRow(
                title: String(localized: "Upload Past Workouts"),
                detail: String(localized: "\(presenter.backfillCount) workouts not on Strava"),
                symbol: Symbol.history, isPicked: false
            ) {
                presenter.onStravaBackfillPressed()
            }
        }
        if let progress = presenter.uploadProgress {
            VStack(spacing: Spacing.m) {
                LoadBar(done: progress.done, total: progress.total)
                Text("\(progress.done) of \(progress.total) workouts on Strava").plateFont(.detail).monospacedDigit()
            }
            .frame(maxWidth: .infinity)
            .padding(PlateMetrics.padding)
            .plateSurface()
            .accessibilityElement(children: .combine)
        } else if let pending = presenter.pendingUploadsText {
            Label(pending, systemImage: Symbol.duration).plateFont(.note).foregroundStyle(.inkSecondary)
        }
        #if DEV || MOCK
        // Posts a real activity to the person's Strava account, so development builds only.
        if presenter.isTestingStravaUpload {
            ProgressView()
        } else {
            Button("Test Upload") { presenter.onStravaTestUploadPressed() }.buttonStyle(.plateQuiet)
        }
        #endif
    }
}

extension CoreBuilder {
    
    func integrationsView(router: AnyRouter, delegate: IntegrationsDelegate) -> some View {
        IntegrationsView(
            presenter: IntegrationsPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            delegate: delegate
        )
    }
    
}

extension CoreRouter {
    
    func showIntegrationsView(delegate: IntegrationsDelegate) {
        router.showScreen(.push) { router in
            builder.integrationsView(router: router, delegate: delegate)
        }
    }
    
}

#Preview {
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    let delegate = IntegrationsDelegate()
    
    return RouterView { router in
        builder.integrationsView(router: router, delegate: delegate)
    }
    
}
