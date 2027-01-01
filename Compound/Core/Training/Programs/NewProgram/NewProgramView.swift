//
//  NewProgramView.swift
//  Compound
//

import SwiftUI

/// A program begins with its first block: a ready-made one, one of the user's own, or a new one.
struct NewProgramView: View {
    @State var presenter: NewProgramPresenter

    var body: some View {
        PlanPage(title: "", subtitle: "") {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(verbatim: presenter.isAdding ? String(localized: "Add a Block") : String(localized: "New Program"))
                    .plateFont(.figureLarge)
                    .accessibilityAddTraits(.isHeader)
                Text(verbatim: presenter.isAdding ? String(localized: "It goes after the others.") : String(localized: "Pick its first block. One is enough."))
                    .plateFont(.detail)
                    .foregroundStyle(.inkSecondary)
            }
            shelf(.readyMade, title: String(localized: "Ready Made"))
            shelf(.yours, title: String(localized: "Your Blocks"))
            LibraryHeading(title: String(localized: "Or start fresh"))
            ChoiceRow(
                title: String(localized: "Make a new block"), detail: String(localized: "pick its workouts yourself"), symbol: Symbol.add, isPicked: false
            ) { presenter.onNewBlockPressed() }
            .accessibilityIdentifier("NewProgram.newBlock")
            if !presenter.isAdding {
                ChoiceRow(
                    title: String(localized: "Import a Program"),
                    detail: String(localized: "from a photo, a file or text"),
                    symbol: Symbol.importFile,
                    isPicked: false
                ) { presenter.onImportPressed() }
            }
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close) { presenter.onClosePressed() }.accessibilityIdentifier("NewProgram.close")
            }
        }
        .disabled(presenter.isSaving)
        .onAppear { presenter.onViewAppear() }
    }

    @ViewBuilder
    private func shelf(_ shelf: BlockShelf, title: String) -> some View {
        let count = presenter.shelves.blocks(on: shelf).count
        if count > 0 {
            LibraryHeading(title: title, count: count)
            PlateGrid {
                ForEach(presenter.few(of: shelf)) { NewProgramPlate(presenter: presenter, block: $0, shelf: shelf) }
            }
            if presenter.showsAll(of: shelf) {
                ChoiceRow(
                    title: shelf == .readyMade ? String(localized: "All \(count) ready-made") : String(localized: "All \(count) blocks"),
                    symbol: Symbol.library,
                    isPicked: false
                ) { presenter.onAllPressed(shelf) }
            }
        }
    }
}

private struct NewProgramPlate: View {
    let presenter: NewProgramPresenter
    let block: Mesocycle
    let shelf: BlockShelf

    var body: some View {
        LibraryPlate(
            title: block.name, pictures: block.pictures, figure: block.workoutsText, detail: presenter.shelves.detail(of: block)
        ) { Task { await presenter.onBlockPressed(block, on: shelf) } }
        .accessibilityIdentifier("NewProgram.block.\(block.id)")
    }
}

private struct NewProgramBlocksView: View {
    /// Its own, because a screen opened with the page before's router would land behind this one.
    @State var presenter: NewProgramPresenter
    let shelf: BlockShelf

    var body: some View {
        BlocksPage(shelf: shelf, blocks: presenter.shelves.blocks(on: shelf)) {
            NewProgramPlate(presenter: presenter, block: $0, shelf: shelf)
        }
    }
}

extension CoreBuilder {
    func newProgramView(router: AnyRouter, delegate: NewProgramDelegate) -> some View {
        NewProgramView(presenter: newProgramPresenter(router: router, delegate: delegate))
    }

    func newProgramBlocksView(router: AnyRouter, delegate: NewProgramDelegate, shelf: BlockShelf) -> some View {
        NewProgramBlocksView(presenter: newProgramPresenter(router: router, delegate: delegate), shelf: shelf)
    }

    private func newProgramPresenter(router: AnyRouter, delegate: NewProgramDelegate) -> NewProgramPresenter {
        NewProgramPresenter(interactor: interactor, router: CoreRouter(router: router, builder: self), delegate: delegate)
    }
}

extension CoreRouter {
    func showNewProgramView(delegate: NewProgramDelegate) {
        router.showScreen(.fullScreenCover) { router in
            builder.newProgramView(router: router, delegate: delegate)
        }
    }

    func showNewProgramBlocksView(delegate: NewProgramDelegate, shelf: BlockShelf) {
        router.showScreen(.push) { router in
            builder.newProgramBlocksView(router: router, delegate: delegate, shelf: shelf)
        }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { builder.newProgramView(router: $0, delegate: NewProgramDelegate(purpose: .program { _ in })) }
}
