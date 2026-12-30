//
//  MacrocyclesView.swift
//  Compound
//

import SwiftUI

/// The seasons: the one being followed, then the rest.
struct MacrocyclesView: View {

    @State var presenter: MacrocyclesPresenter

    var body: some View {
        PlanPage(title: String(localized: "Seasons"), subtitle: String(localized: "blocks, one after another")) {
            if presenter.isEmpty {
                EmptyPlate(
                    title: String(localized: "No Seasons Yet"),
                    detail: String(localized: "A season runs your blocks one after another."),
                    actionTitle: String(localized: "New Season"),
                    scene: .bar
                ) {
                    presenter.onNewMacrocyclePressed()
                }
            }
            if let current = presenter.current {
                LibraryHeading(title: String(localized: "Following"))
                row(current, isPicked: true)
            }
            if !presenter.others.isEmpty {
                LibraryHeading(title: String(localized: "Saved"), count: presenter.others.count)
                ForEach(presenter.others) { row($0, isPicked: false) }
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Import a Program", systemImage: Symbol.importFile) { presenter.onImportProgramPressed() }
                } label: {
                    Image(systemName: Symbol.more)
                }
                .accessibilityLabel("More")
            }
        }
        .footCard(phase: presenter.isEmpty) {
            if !presenter.isEmpty {
                Button("New Season", systemImage: Symbol.add) { presenter.onNewMacrocyclePressed() }
                    .buttonStyle(.platePrimaryWide)
            }
        }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    private func row(_ macrocycle: Macrocycle, isPicked: Bool) -> some View {
        ChoiceRow(
            title: macrocycle.name,
            detail: presenter.subtitle(for: macrocycle),
            symbol: Symbol.macrocycle,
            isPicked: isPicked
        ) {
            presenter.onMacrocyclePressed(macrocycle)
        }
    }
}

extension CoreBuilder {
    func macrocyclesView(router: AnyRouter) -> some View {
        MacrocyclesView(
            presenter: MacrocyclesPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            )
        )
    }
}

extension CoreRouter {
    /// Browsing, so a push on the Training tab's stack.
    func showMacrocyclesView() {
        router.showScreen(.push) { router in
            builder.macrocyclesView(router: router)
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    RouterView { router in
        builder.macrocyclesView(router: router)
    }
}
