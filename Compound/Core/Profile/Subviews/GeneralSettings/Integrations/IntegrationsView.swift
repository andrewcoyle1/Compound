import SwiftUI

struct IntegrationsDelegate {
    
}

struct IntegrationsView: View {
    
    @State var presenter: IntegrationsPresenter
    let delegate: IntegrationsDelegate
    
    var body: some View {
        PlanPage(title: String(localized: "Connections"), subtitle: "") {
            health
            if presenter.offersSleepSwitch { sleep }
            if let letGoAt = presenter.stravaLetGoAt { stravaLetGo(letGoAt) } else { strava }
            if presenter.stravaIsConnected { uploads }
        }
        .onAppear {
            presenter.onViewAppear()
        }
        .onDisappear {
            presenter.onViewDisappear()
        }
    }

    // MARK: - Apple Health

    @ViewBuilder private var health: some View {
        switch presenter.health {
        case .silent(let since):
            plate {
                heading(String(localized: "Health sends nothing"), presenter.since(since), symbol: Symbol.warning)
                Text("It may be switched off in Health itself. We are not told.").plateFont(.detail)
                ProgressNote(
                    symbol: Symbol.info, title: String(localized: "In the Health app"),
                    detail: String(localized: "Sharing, Apps, Compound, Turn On All.")
                )
                FlowLayout(spacing: Spacing.s) {
                    Button("Open Health") { presenter.onOpenHealthPressed() }.buttonStyle(.platePrimary)
                    Button("Weigh In by Hand") { presenter.onWeighInPressed() }.buttonStyle(.plateQuiet)
                }
            }
        case .sending:
            plate { heading(String(localized: "Apple Health"), String(localized: "Steps are coming in"), symbol: Symbol.steps) }
        case .never:
            plate {
                heading(String(localized: "Apple Health"), String(localized: "Not connected"), symbol: Symbol.steps)
                Text("Your steps come in by themselves.").plateFont(.note).foregroundStyle(.inkSecondary)
                Button("Connect Apple Health") { presenter.onHealthConnectPressed() }.buttonStyle(.plateQuiet)
            }
        }
    }

    private var sleep: some View {
        plate {
            Toggle(isOn: presenter.readsSleep) {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text("Tell me after a short night").plateFont(.plateTitle)
                    Text("Reads how long you slept. It stays on this iPhone.").plateFont(.note).foregroundStyle(.inkSecondary)
                }
            }
            .accessibilityIdentifier("Integrations.sleep")
        }
    }

    private func heading(_ title: String, _ detail: String, symbol: String) -> some View {
        HStack(spacing: Spacing.m) {
            Image(systemName: symbol).plateFont(.title).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(verbatim: title).plateFont(.title)
                Text(verbatim: detail).plateFont(.detail).foregroundStyle(.inkSecondary)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private func plate(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Spacing.m, content: content)
            .padding(PlateMetrics.padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .plateSurface()
    }

    // MARK: - Strava

    private func stravaLetGo(_ date: Date) -> some View {
        plate {
            heading(String(localized: "Strava let go"), presenter.since(date), symbol: Symbol.cardio)
            Text("Nothing you logged is lost.").plateFont(.detail)
            if presenter.pendingCount > 0 {
                ProgressNote(
                    symbol: Symbol.duration, title: String(localized: "\(presenter.pendingCount) workouts wait"),
                    detail: String(localized: "They go up once you connect.")
                )
            }
            if presenter.postedCount > 0 {
                ProgressNote(
                    symbol: Symbol.selected, title: String(localized: "\(presenter.postedCount) stay on Strava"),
                    detail: String(localized: "What we sent before.")
                )
            }
            Button { presenter.onStravaConnectPressed() } label: {
                if presenter.isConnectingStrava { ProgressView() } else { Text("Connect Again") }
            }
            .buttonStyle(.platePrimary)
            .disabled(presenter.isConnectingStrava)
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
