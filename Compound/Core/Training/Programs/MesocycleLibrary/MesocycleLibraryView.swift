//
//  MesocycleLibraryView.swift
//  Compound
//
//  Created by Andrew Coyle on 18/10/2025.
//

import SwiftUI

/// The plan being followed, the season it is part of, and every other plan to pick from.
struct MesocycleLibraryView: View {

    @State var presenter: MesocycleLibraryPresenter

    var body: some View {
        PlanPage(title: String(localized: "Programs"), subtitle: "") {
            if let following = presenter.following {
                followingCard(following).settles(0)
            }
            if let season = presenter.season {
                SeasonStrip(name: season.name, blocks: presenter.blocks(of: season)) { presenter.onSeasonPressed(season) }
                    .settles(1)
            }
            yours
            if !presenter.prebuiltMesocycles.isEmpty {
                LibraryHeading(title: String(localized: "Ready Made"), count: presenter.prebuiltMesocycles.count)
                PlateGrid {
                    ForEach(presenter.prebuiltMesocycles) { mesocycle in
                        plate(mesocycle) { presenter.onPrebuiltMesocyclePressed(mesocycle) }
                    }
                }
            }
            PlateGrid {
                LinkPlate(title: String(localized: "Seasons"), symbol: Symbol.macrocycle) { presenter.onAllSeasonsPressed() }
                if presenter.hasFinishedBlocks {
                    LinkPlate(title: String(localized: "Plans You Finished"), symbol: Symbol.history) { presenter.onFinishedPressed() }
                }
            }
            .padding(.top, Spacing.s)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("New Block", systemImage: Symbol.add) { presenter.onCreateMesocyclePressed() }
                    Button("New Season", systemImage: Symbol.macrocycle) { presenter.onNewSeasonPressed() }
                    Button("Import a Program", systemImage: Symbol.importFile) { presenter.onImportProgramPressed() }
                } label: {
                    Image(systemName: Symbol.add)
                }
                .accessibilityLabel("Add a program")
            }
        }
        .footCard { foot }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    // MARK: - Following

    private func followingCard(_ following: MesocycleLibraryPresenter.Following) -> some View {
        Button {
            if let mesocycle = presenter.activeMesocycle { presenter.onSavedMesocyclePressed(mesocycle) }
        } label: {
            HStack(spacing: Spacing.m) {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text("Following").plateFont(.detailStrong).foregroundStyle(.inkSecondary)
                    Text(verbatim: following.name).plateFont(.title).multilineTextAlignment(.leading)
                    Text("\(following.done) of \(following.total) workouts done").plateFont(.detail).foregroundStyle(.inkSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                SweepRing(fraction: following.fraction, color: .doneMark) {
                    Text(following.done, format: .number).plateFont(.figure)
                }
                .frame(width: PlateMetrics.ringSize, height: PlateMetrics.ringSize)
                .accessibilityHidden(true)
            }
            .padding(Spacing.l)
            .plateSurface()
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the plan to edit")
    }

    // MARK: - The plans

    @ViewBuilder
    private var yours: some View {
        let others = presenter.nonActiveMesocycles
        LibraryHeading(title: String(localized: "Your Programs"), count: others.isEmpty ? nil : others.count)
        PlateGrid {
            ForEach(others) { mesocycle in
                plate(mesocycle) { presenter.onSavedMesocyclePressed(mesocycle) }
                    .contextMenu {
                        Button("Share with Friends", systemImage: Symbol.share) { presenter.onSharePressed(mesocycle) }
                        Button("Delete", systemImage: Symbol.delete, role: .destructive) { presenter.showDeleteAlert(mesocycle: mesocycle) }
                    }
                    .accessibilityAction(named: "Share with Friends") { presenter.onSharePressed(mesocycle) }
                    .accessibilityAction(named: "Delete") { presenter.showDeleteAlert(mesocycle: mesocycle) }
            }
            NewPlate(title: String(localized: "Import a Program"), symbol: Symbol.importFile) { presenter.onImportProgramPressed() }
        }
    }

    private func plate(_ mesocycle: Mesocycle, action: @escaping () -> Void) -> some View {
        LibraryPlate(
            title: mesocycle.name,
            images: presenter.artNames(of: mesocycle),
            figure: presenter.workouts(of: mesocycle),
            detail: presenter.rounds(of: mesocycle),
            action: action
        )
    }

    // MARK: - The foot

    @ViewBuilder
    private var foot: some View {
        if let following = presenter.following {
            FootFigure(figure: following.left.formatted(), detail: String(localized: "workouts to the end")) {
                if let mesocycle = presenter.activeMesocycle {
                    Button("Edit Plan", systemImage: Symbol.edit) { presenter.onSavedMesocyclePressed(mesocycle) }.buttonStyle(.plateRound)
                }
                newBlock
            }
        } else {
            FootFigure(figure: presenter.savedMesocycles.count.formatted(), detail: String(localized: "programs of your own")) { newBlock }
        }
    }

    private var newBlock: some View {
        Button("New Block") { presenter.onCreateMesocyclePressed() }.buttonStyle(.platePrimary)
    }
}

/// The season's blocks in a row, each as wide as its rounds: full when done, part full for the one under way.
private struct SeasonStrip: View {
    let name: String
    let blocks: [MesocycleLibraryPresenter.SeasonBlock]
    let action: () -> Void

    private enum Metrics {
        /// A round's width, and the least a block takes.
        static let round: CGFloat = 20
        static let least: CGFloat = 84
        static let height: CGFloat = 40
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            HStack {
                Text(verbatim: name).plateFont(.plateTitle)
                Spacer()
                Text("rounds").plateFont(.note).foregroundStyle(.inkSecondary)
            }
            .padding(.horizontal, Spacing.l)
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: Spacing.xs) {
                    ForEach(blocks) { block($0) }
                    addBlock
                }
                .padding(.horizontal, Spacing.l)
            }
            .scrollIndicators(.hidden)
        }
        .padding(.vertical, Spacing.l)
        .plateSurface()
        .contentShape(.rect)
        .onTapGesture(perform: action)
        .accessibilityAction(named: "Open the season", action)
    }

    private func block(_ block: MesocycleLibraryPresenter.SeasonBlock) -> some View {
        let width = max(Metrics.least, CGFloat(block.rounds) * Metrics.round)
        let shape = RoundedRectangle(cornerRadius: Radius.m, style: .continuous)
        return VStack(alignment: .leading, spacing: Spacing.xs) {
            ZStack(alignment: .leading) {
                Rectangle().fill(.quietFill)
                Rectangle().fill(.doneMark).frame(width: width * block.fraction)
                HStack(spacing: Spacing.xxs) {
                    if block.fraction >= 1 { Image(systemName: Symbol.selected) }
                    Text(block.rounds, format: .number)
                }
                .plateFont(.figureMini)
                .frame(maxWidth: .infinity)
            }
            .frame(width: width, height: Metrics.height)
            .clipShape(shape)
            .overlay { if block.isCurrent { shape.strokeBorder(.tint, lineWidth: PlateMetrics.ring) } }
            Text(verbatim: block.name)
                .plateFont(.note)
                .foregroundStyle(block.isCurrent ? .inkPrimary : .inkSecondary)
                .lineLimit(1)
                .frame(width: width, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(block.name), \(block.rounds) rounds"))
        .accessibilityValue(block.isCurrent ? Text("Now") : block.fraction >= 1 ? Text("Done") : Text("To come"))
    }

    private var addBlock: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Image(systemName: Symbol.add)
                    .plateFont(.detailStrong)
                    .frame(width: Metrics.least, height: Metrics.height)
                    .background { DashedOutline(radius: Radius.m) }
                Text("Add a Block").plateFont(.note).lineLimit(1)
            }
            .foregroundStyle(.inkSecondary)
        }
        .buttonStyle(.platePress)
    }
}

extension CoreBuilder {
    func mesocycleLibraryView(router: AnyRouter) -> some View {
        MesocycleLibraryView(
            presenter: MesocycleLibraryPresenter(interactor: interactor, router: CoreRouter(router: router, builder: self))
        )
    }
}

extension CoreRouter {
    /// Browsing, so a push on the Training tab's stack; the system Back button closes it.
    func showMesocycleLibraryView() {
        router.showScreen(.push) { router in
            builder.mesocycleLibraryView(router: router)
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    RouterView { router in
        builder.mesocycleLibraryView(router: router)
    }
    
}
