//
//  MacrocycleDetailView.swift
//  Compound
//

import SwiftUI

/// A season: its blocks in order, the one to start from black, and the round of it to start at.
struct MacrocycleDetailView: View {

    @State var presenter: MacrocycleDetailPresenter

    var body: some View {
        PlanPage(title: presenter.title, subtitle: presenter.summary) {
            TextField("Name this season", text: $presenter.name)
                .plateFont(.title)
                .submitLabel(.done)
                .padding(PlateMetrics.padding)
                .plateSurface()
            blocks
            if !presenter.mesocycleIds.isEmpty { start }
            library
        }
        .toolbar { toolbarContent }
        .footCard(foldsBesideTab: true) {
            AdaptiveStack(spacing: Spacing.s) {
                Button("Save") { presenter.onSavePressed() }
                    .buttonStyle(.plateQuietWide)
                    .leftOutWhenFolded()
                Button(presenter.startButtonTitle, systemImage: Symbol.start) { presenter.onStartPressed() }
                    .buttonStyle(.platePrimaryWide)
            }
            .disabled(!presenter.canSave)
        }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    // MARK: - Its blocks

    @ViewBuilder
    private var blocks: some View {
        LibraryHeading(title: String(localized: "Its Blocks"))
        if presenter.entries.isEmpty {
            Text("Add blocks below. They run in this order.").plateFont(.detail).foregroundStyle(.inkSecondary)
        }
        ForEach(presenter.entries, id: \.index) { entry in
            block(entry.mesocycle, at: entry.index)
                .movesByDragging(String(entry.index)) { dragged in
                    guard let from = Int(dragged) else { return }
                    presenter.onBlockMoved(from: from, to: entry.index)
                }
        }
    }

    private func block(_ mesocycle: Mesocycle, at index: Int) -> some View {
        let isPicked = index == presenter.startMesocycleIndex
        let surface: PlateSurface = isPicked ? .picked : .surface
        return Button { presenter.startMesocycleIndex = index } label: {
            HStack(spacing: Spacing.l) {
                Text(index + 1, format: .number).plateFont(.figure)
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(verbatim: mesocycle.name).plateFont(.plateTitle)
                    Text(verbatim: presenter.detail(of: mesocycle)).plateFont(.detail).foregroundStyle(surface.softInk)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(Spacing.l)
            // The menu is laid over this end.
            .padding(.trailing, PlateMetrics.target - Spacing.l)
            .plateSurface(surface)
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isPicked ? .isSelected : [])
        .accessibilityHint("Starts the season here")
        .overlay(alignment: .trailing) {
            Menu { actions(at: index) } label: {
                Image(systemName: Symbol.more)
                    .plateFont(.plateTitle)
                    .foregroundStyle(surface.ink)
                    .frame(width: PlateMetrics.target, height: PlateMetrics.target)
                    .contentShape(.rect)
            }
            .accessibilityLabel(Text("More for \(mesocycle.name)"))
        }
    }

    @ViewBuilder
    private func actions(at index: Int) -> some View {
        Button("Earlier", systemImage: Symbol.moveEarlier) { presenter.onBlockMoved(from: index, to: index - 1) }
            .disabled(index == 0)
        Button("Later", systemImage: Symbol.moveLater) { presenter.onBlockMoved(from: index, to: index + 1) }
            .disabled(index >= presenter.mesocycleIds.count - 1)
        Button("Take Out", systemImage: Symbol.delete, role: .destructive) { presenter.onDeleteMesocycles(at: [index]) }
    }

    // MARK: - Where to start

    private var start: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text("Starts at block \(presenter.startMesocycleIndex + 1), round \(presenter.startMicrocycleIndex + 1)")
                .plateFont(.plateTitle)
            Text("Joining part-way through? Pick your block and your round. What comes before counts as done.")
                .plateFont(.detail)
                .foregroundStyle(.inkSecondary)
            if presenter.startMicrocycleCount > 1 {
                FlowLayout(spacing: Spacing.s) {
                    ForEach(0..<presenter.startMicrocycleCount, id: \.self) { round in
                        Button((round + 1).formatted()) { presenter.startMicrocycleIndex = round }
                            .buttonStyle(PickStyle(isPicked: round == presenter.startMicrocycleIndex, isOnCanvas: false))
                            .accessibilityLabel(Text("Round \(round + 1)"))
                    }
                }
                .padding(.top, Spacing.xs)
            }
        }
        .padding(Spacing.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface()
    }

    // MARK: - Blocks to add

    @ViewBuilder
    private var library: some View {
        LibraryHeading(title: String(localized: "Add a Block"))
        if presenter.library.isEmpty {
            Text("Make or start a block first, then build a season from it.").plateFont(.detail).foregroundStyle(.inkSecondary)
        }
        PlateGrid {
            ForEach(presenter.library) { mesocycle in
                AddPlate(title: mesocycle.name, detail: presenter.detail(of: mesocycle)) { presenter.onAddMesocyclePressed(mesocycle) }
                    .accessibilityHint("Adds this block next")
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        if !presenter.isNew {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Delete Season", systemImage: Symbol.delete, role: .destructive) { presenter.onDeletePressed() }
                } label: {
                    Image(systemName: Symbol.more)
                }
                .accessibilityLabel("More")
            }
        }
    }
}

extension CoreBuilder {
    func macrocycleDetailView(router: AnyRouter, delegate: MacrocycleDetailDelegate) -> some View {
        MacrocycleDetailView(
            presenter: MacrocycleDetailPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                delegate: delegate
            )
        )
    }
}

extension CoreRouter {
    func showMacrocycleDetailView(delegate: MacrocycleDetailDelegate) {
        router.showScreen(.push) { router in
            builder.macrocycleDetailView(router: router, delegate: delegate)
        }
    }
}

#Preview("New") {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    RouterView { router in
        builder.macrocycleDetailView(router: router, delegate: MacrocycleDetailDelegate())
    }
}
