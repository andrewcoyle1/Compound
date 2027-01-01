//
//  MacrocycleDetailView.swift
//  Compound
//

import SwiftUI

/// A program: its blocks in order, what is done in soft orange and the one under way in black.
struct MacrocycleDetailView: View {

    @State var presenter: MacrocycleDetailPresenter

    private var isNaming: Bool { presenter.isNaming || presenter.namingPlace != nil }

    var body: some View {
        PlanPage(title: "", subtitle: "") {
            NameTitle(
                name: presenter.program.name,
                subtitle: presenter.program.summary,
                isEditing: $presenter.isNaming,
                onInfo: { presenter.onInfoPressed() },
                onRename: { name in Task { await presenter.onRenamed(name) } }
            )
            VStack(spacing: Spacing.s) {
                ForEach(presenter.program.blocks) { block in
                    row(block)
                        .movesByDragging(String(block.place)) { dragged in Task { await presenter.onDropped(dragged, on: block) } }
                }
                AddRow(title: String(localized: "Add a Block")) { presenter.onAddPressed() }
                    .accessibilityIdentifier("Program.addBlock")
            }
            if presenter.canMoveAny {
                Text("Hold a block to move it.").plateFont(.detail).foregroundStyle(.inkSecondary)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .toolbar { toolbar }
        .footCard(phase: footPhase, foldsBesideTab: true, staysWhole: isNaming || presenter.change != nil) { foot }
        .reducedMotionAnimation(.plate, value: presenter.program.macrocycle.mesocycleIds)
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    // MARK: - Its blocks

    private func row(_ block: Program.Block) -> some View {
        let isEditing = presenter.namingPlace == block.place
        let state = presenter.program.state(of: block)
        let surface: PlateSurface = isEditing ? .surface : state == .done ? .done : state == .now ? .picked : .surface
        return HStack(spacing: Spacing.l) {
            Group {
                if state == .done { Image(systemName: Symbol.selected) } else { Text(block.place + 1, format: .number) }
            }
            .plateFont(.figure)
            .frame(minWidth: PlateMetrics.stepCircle)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                if isEditing {
                    NameField(name: block.mesocycle.name, font: .plateTitle, isEditing: editing(block)) { name in
                        Task { await presenter.onRenamed(block, to: name) }
                    }
                } else {
                    Text(verbatim: block.mesocycle.name).plateFont(.plateTitle)
                }
                Text(verbatim: presenter.detail(of: block)).plateFont(.detail).foregroundStyle(surface.softInk)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(Spacing.l)
        // The menu is laid over this end.
        .padding(.trailing, PlateMetrics.target - Spacing.l)
        .plateSurface(surface, isRinged: isEditing)
        .contentShape(.rect)
        .onTapGesture { presenter.onBlockPressed(block) }
        .accessibilityElement(children: isEditing ? .contain : .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("Program.block.\(block.place + 1)")
        .overlay(alignment: .trailing) {
            Menu { actions(block) } label: {
                Image(systemName: Symbol.more)
                    .plateFont(.plateTitle)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .foregroundStyle(surface.ink)
                    .frame(width: PlateMetrics.target, height: PlateMetrics.target)
                    .contentShape(.rect)
            }
            .accessibilityLabel(Text("More for \(block.mesocycle.name)"))
            .accessibilityIdentifier("Program.more.\(block.place + 1)")
        }
    }

    private func editing(_ block: Program.Block) -> Binding<Bool> {
        Binding {
            presenter.namingPlace == block.place
        } set: { isEditing in
            if isEditing { presenter.namingPlace = block.place } else if presenter.namingPlace == block.place { presenter.namingPlace = nil }
        }
    }

    @ViewBuilder
    private func actions(_ block: Program.Block) -> some View {
        Button("Rename", systemImage: Symbol.edit) { presenter.onRenamePressed(block) }
        Button("Earlier", systemImage: Symbol.rose) { Task { await presenter.onMovePressed(block, by: -1) } }
            .disabled(!presenter.canMove(block, by: -1))
        Button("Later", systemImage: Symbol.fell) { Task { await presenter.onMovePressed(block, by: 1) } }
            .disabled(!presenter.canMove(block, by: 1))
        Button("Start from Here", systemImage: Symbol.start) { presenter.onStartPressed(at: block) }
        Divider()
        Button("Take Out", systemImage: Symbol.delete, role: .destructive) { Task { await presenter.onTakeOutPressed(block) } }
            .disabled(!presenter.canTakeOut(block))
    }

    // MARK: - The foot

    private var footPhase: Int { isNaming ? 1 : presenter.change == nil ? 0 : 2 }

    @ViewBuilder
    private var foot: some View {
        if isNaming {
            NamingFoot(others: presenter.othersWithName) { presenter.endNaming() }
        } else if let change = presenter.change {
            ChangeFoot(change: change) { Task { await presenter.onUndoPressed() } } main: { main.buttonStyle(.platePrimaryWide) }
                .disabled(presenter.isSaving)
        } else {
            FootFigure(figure: presenter.footFigure.figure, detail: presenter.footFigure.detail, foldsToButton: true) { main.buttonStyle(.platePrimary) }
        }
    }

    private var main: some View {
        Button(mainTitle, systemImage: Symbol.start) { presenter.onMainPressed() }.accessibilityIdentifier("Program.main")
    }

    private var mainTitle: String {
        switch presenter.main {
        case .start: return String(localized: "Start Program")
        case .whatNext: return String(localized: "What's Next")
        case .nextWorkout: return String(localized: "Next Workout")
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button("Rename", systemImage: Symbol.edit) { presenter.onRenamePressed() }
                if presenter.isFollowed {
                    Button("Start Again", systemImage: Symbol.undo) { presenter.onStartAgainPressed() }
                }
                Divider()
                Button("Delete Program", systemImage: Symbol.delete, role: .destructive) { presenter.onDeletePressed() }
            } label: {
                Label("More", systemImage: Symbol.more)
            }
            .accessibilityIdentifier("Program.more")
        }
    }
}

/// A program's page. One block opens straight on its workouts, and once it has another it is the list of them.
private struct ProgramScreen: View {
    let builder: CoreBuilder
    let router: AnyRouter
    @State var delegate: MacrocycleDetailDelegate
    /// Settled as it opens: taking blocks out must not change the page under the finger.
    @State private var block: Mesocycle?

    init(builder: CoreBuilder, router: AnyRouter, delegate: MacrocycleDetailDelegate) {
        self.builder = builder
        self.router = router
        _delegate = State(initialValue: delegate)
        let blocks = Program(delegate.macrocycle, mesocycles: builder.interactor.mesocycles).blocks
        _block = State(initialValue: delegate.macrocycle.isSingle && blocks.count == 1 ? blocks[0].mesocycle : nil)
    }

    var body: some View {
        if let block {
            builder.editMesocycleView(router: router, delegate: EditMesocycleDelegate(
                mesocycle: block, macrocycle: delegate.macrocycle, place: 0,
                onBlockAdded: { change in
                    delegate.change = change
                    self.block = nil
                }
            ))
        } else {
            builder.programBlocksView(router: router, delegate: delegate)
        }
    }
}

extension CoreBuilder {
    func macrocycleDetailView(router: AnyRouter, delegate: MacrocycleDetailDelegate) -> some View {
        ProgramScreen(builder: self, router: router, delegate: delegate)
    }

    fileprivate func programBlocksView(router: AnyRouter, delegate: MacrocycleDetailDelegate) -> some View {
        MacrocycleDetailView(presenter: MacrocycleDetailPresenter(
            interactor: interactor, router: CoreRouter(router: router, builder: self), delegate: delegate
        ))
    }
}

extension CoreRouter {
    func showMacrocycleDetailView(delegate: MacrocycleDetailDelegate) {
        router.showScreen(.push) { router in
            builder.macrocycleDetailView(router: router, delegate: delegate)
        }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { builder.macrocycleDetailView(router: $0, delegate: MacrocycleDetailDelegate(macrocycle: .mock)) }
}
