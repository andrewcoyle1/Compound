import SwiftUI
import AppIntents

struct SiriDelegate {
    
}

struct SiriView: View {
    
    @State var presenter: SiriPresenter
    let delegate: SiriDelegate
    
    /// The four App Shortcuts the app really ships (`CompoundAppShortcuts`). They work in Siri, Spotlight
    /// and the Shortcuts app with no setup; this screen says what to say.
    var body: some View {
        PlanPage(title: String(localized: "Siri"), subtitle: "") {
            Text("Just say it").plateFont(.title)
            phrase("“Start a workout in Compound”", detail: "Start Workout", systemImage: Symbol.start)
            phrase("“Log my weight in Compound”", detail: "Log Weight", systemImage: Symbol.scaleWeight)
            phrase("“How many workouts this week in Compound”", detail: "Workouts This Week", systemImage: Symbol.calendar)
            phrase("“What's my workout today in Compound”", detail: "Today's Workout", systemImage: Symbol.workout)
            ShortcutsLink().padding(.top, Spacing.s)
            Text("Add these to the Shortcuts app to run them from your Home Screen or Action button.")
                .plateFont(.note)
                .foregroundStyle(.inkSecondary)
        }
        .onAppear {
            presenter.onViewAppear()
        }
        .onDisappear {
            presenter.onViewDisappear()
        }
    }

    private func phrase(_ words: LocalizedStringKey, detail: LocalizedStringKey, systemImage: String) -> some View {
        HStack(spacing: Spacing.l) {
            Image(systemName: systemImage).plateFont(.plateTitle).frame(width: ControlSize.icon).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(words).plateFont(.plateTitle)
                Text(detail).plateFont(.note).foregroundStyle(.inkSecondary)
            }
            Spacer(minLength: 0)
        }
        .padding(PlateMetrics.padding)
        .plateSurface()
        .accessibilityElement(children: .combine)
    }
}

extension CoreBuilder {
    
    func siriView(router: AnyRouter, delegate: SiriDelegate) -> some View {
        SiriView(
            presenter: SiriPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            delegate: delegate
        )
    }
    
}

extension CoreRouter {
    
    func showSiriView(delegate: SiriDelegate) {
        router.showScreen(.push) { router in
            builder.siriView(router: router, delegate: delegate)
        }
    }
    
}

#Preview {
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    let delegate = SiriDelegate()
    
    return RouterView { router in
        builder.siriView(router: router, delegate: delegate)
    }
    
}
