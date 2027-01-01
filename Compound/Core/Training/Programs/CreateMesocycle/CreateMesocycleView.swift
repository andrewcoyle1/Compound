import SwiftUI

struct CreateMesocycleDelegate {
    /// Set by onboarding, which pushes this flow and resumes when it finishes. Nil when the flow
    /// is a cover, with a close button of its own.
    let onComplete: (@Sendable () -> Void)?

    /// Opened from New Program, which has the cover's close button.
    let isPushed: Bool

    init(onComplete: (@Sendable () -> Void)? = nil, isPushed: Bool = false) {
        self.onComplete = onComplete
        self.isPushed = isPushed
    }
}

/// What a new plan starts from. Each choice opens it ready to change.
struct CreateMesocycleView: View {

    @State var presenter: CreateMesocyclePresenter

    var body: some View {
        PlanPage(title: String(localized: "A New Block"), subtitle: "") {
            Text("Start from…").plateFont(.figureLarge).accessibilityAddTraits(.isHeader)
            if !presenter.recent.isEmpty { recent.settles(0) }
            if presenter.firstDay != nil {
                ChoiceRow(
                    title: String(localized: "Never lifted?"),
                    detail: String(localized: "Three lifts are plenty for the first day."),
                    symbol: Symbol.workout,
                    isPicked: false
                ) { presenter.onFirstDayPressed() }
                .settles(0)
            }
            PlateGrid {
                start("A Ready-Made Block", "by days, for your gym", Symbol.library, id: "readyMade") { presenter.onReadyMadePressed() }
                if !presenter.yours.isEmpty {
                    start("One of Yours", "copy, then change", Symbol.duplicate, id: "yours") { presenter.onYoursPressed() }
                }
                if presenter.canImport {
                    start("A Photo of It", "a notebook, or a screenshot", Symbol.camera, id: "photo") { presenter.onPhotoPressed() }
                    start("A File", "a spreadsheet, or a shared program", Symbol.importFile, id: "file") { presenter.onImportPressed() }
                }
                start("Nothing", "one day at a time", Symbol.add, id: "nothing") { presenter.onNothingPressed() }
            }
            .settles(1)
        }
        .toolbar {
            if presenter.canClose {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { presenter.onClosePressed() }.accessibilityIdentifier("CreateProgram.close")
                }
            }
        }
        .footAction(mainTitle, symbol: presenter.recent.isEmpty ? Symbol.library : Symbol.selected) {
            if presenter.recent.isEmpty { presenter.onReadyMadePressed() } else { presenter.onRecentPressed() }
        }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    private var mainTitle: String {
        presenter.recent.isEmpty
            ? String(localized: "See the Ready-Made Blocks")
            : String(localized: "Use My Last \(presenter.recent.count) Workouts")
    }

    private var recent: some View {
        Button { presenter.onRecentPressed() } label: {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                HStack(spacing: Spacing.s) {
                    ForEach(presenter.recentArt, id: \.self) { ExerciseArt(imageName: $0.imageName, focus: $0.focus).frame(maxWidth: .infinity) }
                }
                .frame(height: PlateMetrics.ringSize)
                Text("What you’ve been doing").plateFont(.title)
                Text("Your last \(presenter.recent.count) different workouts, as a round").plateFont(.detail).foregroundStyle(.inkSecondary)
                Text(verbatim: presenter.recent.map(\.name).formatted(.list(type: .and))).plateFont(.note).foregroundStyle(.inkSecondary)
            }
            .multilineTextAlignment(.leading)
            .padding(Spacing.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .plateSurface()
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private func start(
        _ title: LocalizedStringKey, _ detail: LocalizedStringKey, _ symbol: String, id: String, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: Spacing.xs) {
                Image(systemName: symbol).plateFont(.title)
                Text(title).plateFont(.plateTitle)
                Text(detail).plateFont(.note).foregroundStyle(.inkSecondary)
            }
            .multilineTextAlignment(.center)
            .padding(PlateMetrics.padding)
            .frame(maxWidth: .infinity, minHeight: PlateMetrics.height, maxHeight: .infinity)
            .plateSurface(.missing)
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("CreateProgram.\(id)")
    }
}

extension CoreBuilder {
    func createMesocycleView(router: AnyRouter, delegate: CreateMesocycleDelegate) -> some View {
        CreateMesocycleView(
            presenter: CreateMesocyclePresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                delegate: delegate
            )
        )
    }
}

extension CoreRouter {

    func showCreateMesocycleView(delegate: CreateMesocycleDelegate) {
        router.showScreen(delegate.isPushed ? .push : .fullScreenCover) { router in
            builder.createMesocycleView(router: router, delegate: delegate)
        }
    }
}

#Preview("From the library") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.createMesocycleView(router: router, delegate: CreateMesocycleDelegate())
    }
}

#Preview("In onboarding") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.createMesocycleView(router: router, delegate: CreateMesocycleDelegate(onComplete: { }))
    }
}
