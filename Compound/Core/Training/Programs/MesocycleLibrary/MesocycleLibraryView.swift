//
//  MesocycleLibraryView.swift
//  Compound
//
//  Created by Andrew Coyle on 18/10/2025.
//

import SwiftUI

struct MesocycleLibraryDelegate {
    /// Opened to pick a plan for somewhere else, which starting one goes back to.
    var isPicking = false
}

/// The program being followed, the others, and the blocks to make one from.
struct MesocycleLibraryView: View {

    @State var presenter: MesocycleLibraryPresenter

    var body: some View {
        PlanPage(title: String(localized: "Programs"), subtitle: "") {
            if let following = presenter.following {
                followingCard(following).settles(0)
                programs
                shelf(.readyMade, title: String(localized: "Ready Made"))
                PlateGrid {
                    if presenter.showsAll(of: .readyMade) { all(.readyMade) }
                    WideLink(title: String(localized: "Import"), symbol: Symbol.importFile) { presenter.onImportProgramPressed() }
                }
            } else {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text("Pick one to follow").plateFont(.figureLarge).accessibilityAddTraits(.isHeader)
                    Text("Or make your own. You can change it at any time.").plateFont(.detail).foregroundStyle(.inkSecondary)
                }
                programs
                shelf(.readyMade, title: String(localized: "Ready Made"))
                if presenter.showsAll(of: .readyMade) { all(.readyMade) }
                ChoiceRow(
                    title: String(localized: "Import a Program"),
                    detail: String(localized: "from a photo, a file or text"),
                    symbol: Symbol.importFile,
                    isPicked: false
                ) { presenter.onImportProgramPressed() }
            }
            blocks
        }
        .footCard(foldsBesideTab: true) { foot }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    // MARK: - Following

    private func followingCard(_ program: Program) -> some View {
        Button { presenter.onProgramPressed(program) } label: {
            VStack(alignment: .leading, spacing: Spacing.m) {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text("Following").plateFont(.detailStrong).foregroundStyle(.inkSecondary)
                    Text(verbatim: program.name).plateFont(.title)
                    Text(verbatim: presenter.followingDetail).plateFont(.detail).foregroundStyle(.inkSecondary)
                }
                .multilineTextAlignment(.leading)
                BlockStrip(items: presenter.strip(of: program), showsNames: !program.isSingle)
            }
            .padding(Spacing.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .plateSurface()
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Opens the program")
        .accessibilityIdentifier("Programs.following")
    }

    // MARK: - The other programs

    @ViewBuilder
    private var programs: some View {
        let programs = presenter.programs
        if !programs.isEmpty {
            LibraryHeading(title: String(localized: "Your Programs"), count: programs.count)
            PlateGrid {
                ForEach(programs) { program in
                    ProgramPlate(program: program, strip: presenter.strip(of: program)) { presenter.onProgramPressed(program) }
                        .contextMenu {
                            if program.isSingle, let block = program.blocks.first?.mesocycle {
                                Button("Share with Friends", systemImage: Symbol.share) { presenter.onSharePressed(block) }
                            }
                            Button("Delete Program", systemImage: Symbol.delete, role: .destructive) { presenter.onDeletePressed(program) }
                        }
                        .accessibilityAction(named: "Delete Program") { presenter.onDeletePressed(program) }
                }
            }
        }
    }

    // MARK: - The blocks

    @ViewBuilder
    private func shelf(_ shelf: BlockShelf, title: String) -> some View {
        let count = presenter.shelves.blocks(on: shelf).count
        if count > 0 {
            LibraryHeading(title: title, count: count)
            if shelf == .yours {
                Text("Use one again in any program.").plateFont(.detail).foregroundStyle(.inkSecondary)
            }
            PlateGrid {
                ForEach(presenter.few(of: shelf)) { LibraryBlockPlate(presenter: presenter, block: $0, shelf: shelf) }
            }
        }
    }

    @ViewBuilder
    private var blocks: some View {
        shelf(.yours, title: String(localized: "Your Blocks"))
        PlateGrid {
            if presenter.showsAll(of: .yours) { all(.yours) }
            if presenter.hasFinishedBlocks {
                WideLink(title: String(localized: "Finished"), symbol: Symbol.history) { presenter.onFinishedPressed() }
            }
        }
    }

    private func all(_ shelf: BlockShelf) -> some View {
        WideLink(title: String(localized: "All \(presenter.shelves.blocks(on: shelf).count)"), symbol: Symbol.library) {
            presenter.onAllPressed(shelf)
        }
        .accessibilityIdentifier(shelf == .readyMade ? "Programs.allReadyMade" : "Programs.allYours")
    }

    // MARK: - The foot

    @ViewBuilder
    private var foot: some View {
        if presenter.following != nil {
            FootFigure(figure: presenter.workoutsToGo.formatted(), detail: Program.toGoUnit(presenter.workoutsToGo), foldsToButton: true) {
                new.buttonStyle(.platePrimary)
            }
        } else {
            new.buttonStyle(.platePrimaryWide)
        }
    }

    private var new: some View {
        Button("New Program", systemImage: Symbol.add) { presenter.onNewProgramPressed() }.accessibilityIdentifier("Programs.new")
    }
}

/// A program in the list: its blocks in a row, how many, and how long it is.
private struct ProgramPlate: View {
    let program: Program
    let strip: [BlockStrip.Item]
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: Spacing.s) {
                Text(verbatim: program.name).plateFont(.plateTitle).lineLimit(2).multilineTextAlignment(.leading)
                BlockStrip(items: strip)
                Spacer(minLength: Spacing.s)
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: program.blocksText).plateFont(.figureSmall)
                    Text(verbatim: program.roundsText).plateFont(.note).foregroundStyle(.inkSecondary)
                }
            }
            .padding(PlateMetrics.padding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .plateSurface()
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// A block in the library, with what can be done to one of the user's own.
private struct LibraryBlockPlate: View {
    let presenter: MesocycleLibraryPresenter
    let block: Mesocycle
    let shelf: BlockShelf

    var body: some View {
        let plate = LibraryPlate(
            title: block.name, pictures: block.pictures, figure: block.workoutsText, detail: presenter.shelves.detail(of: block)
        ) { presenter.onBlockPressed(block, on: shelf) }
        if shelf == .yours {
            plate
                .contextMenu {
                    Button("Share with Friends", systemImage: Symbol.share) { presenter.onSharePressed(block) }
                    Button("Delete Block", systemImage: Symbol.delete, role: .destructive) { presenter.showDeleteAlert(mesocycle: block) }
                }
                .accessibilityAction(named: "Share with Friends") { presenter.onSharePressed(block) }
                .accessibilityAction(named: "Delete Block") { presenter.showDeleteAlert(mesocycle: block) }
        } else {
            plate
        }
    }
}

extension CoreBuilder {
    func mesocycleLibraryView(router: AnyRouter, delegate: MesocycleLibraryDelegate = MesocycleLibraryDelegate()) -> some View {
        MesocycleLibraryView(presenter: libraryPresenter(router: router, delegate: delegate))
    }

    /// Every block of one kind. It has a presenter of its own, because a screen opened with the page before's
    /// router would land behind this one.
    func libraryBlocksView(router: AnyRouter, delegate: MesocycleLibraryDelegate, shelf: BlockShelf) -> some View {
        LibraryBlocksView(presenter: libraryPresenter(router: router, delegate: delegate), shelf: shelf)
    }

    private func libraryPresenter(router: AnyRouter, delegate: MesocycleLibraryDelegate) -> MesocycleLibraryPresenter {
        MesocycleLibraryPresenter(interactor: interactor, router: CoreRouter(router: router, builder: self), delegate: delegate)
    }
}

private struct LibraryBlocksView: View {
    @State var presenter: MesocycleLibraryPresenter
    let shelf: BlockShelf

    var body: some View {
        BlocksPage(shelf: shelf, blocks: presenter.shelves.blocks(on: shelf)) {
            LibraryBlockPlate(presenter: presenter, block: $0, shelf: shelf)
        }
    }
}

extension CoreRouter {
    /// Browsing, so a push on the Training tab's stack; the system Back button closes it.
    func showMesocycleLibraryView() {
        showMesocycleLibraryView(delegate: MesocycleLibraryDelegate())
    }

    /// On top, for a second page that asks with the first one's router, as "what's next" does.
    func showMesocycleLibraryView(delegate: MesocycleLibraryDelegate) {
        router.showScreen(.push, location: .append) { router in
            builder.mesocycleLibraryView(router: router, delegate: delegate)
        }
    }

    func showLibraryBlocksView(delegate: MesocycleLibraryDelegate, shelf: BlockShelf) {
        router.showScreen(.push) { router in
            builder.libraryBlocksView(router: router, delegate: delegate, shelf: shelf)
        }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { builder.mesocycleLibraryView(router: $0) }
}
