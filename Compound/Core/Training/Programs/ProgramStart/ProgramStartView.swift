//
//  ProgramStartView.swift
//  Compound
//

import SwiftUI

/// Where a program starts: at its beginning, unless the person is part-way through already. What comes before
/// counts as done.
struct ProgramStartView: View {
    @State var presenter: ProgramStartPresenter

    var body: some View {
        PlanPage(title: String(localized: "Where do you start?"), subtitle: "") {
            VStack(spacing: Spacing.s) {
                ForEach(presenter.blocks) { row($0) }
            }
            if let block = presenter.block, block.rounds > 1 {
                Text("From round").plateFont(.plateTitle).accessibilityAddTraits(.isHeader).padding(.top, Spacing.xs)
                FlowLayout(spacing: Spacing.s) {
                    ForEach(0..<block.rounds, id: \.self) { round in
                        Button((round + 1).formatted()) { presenter.onRoundPressed(round) }
                            .buttonStyle(PickStyle(isPicked: round == presenter.round))
                            .accessibilityLabel(Text("Round \(round + 1)"))
                            .accessibilityAddTraits(round == presenter.round ? .isSelected : [])
                    }
                }
            }
            if let note = presenter.note {
                ProgressNote(symbol: Symbol.swap, title: note.title, detail: note.detail).padding(.top, Spacing.xs)
            }
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close) { presenter.dismiss() }.accessibilityIdentifier("ProgramStart.close")
            }
        }
        .footAction(presenter.mainTitle, symbol: Symbol.start, isEnabled: !presenter.isStarting) {
            Task { await presenter.onStartPressed() }
        }
        .onAppear { presenter.onViewAppear() }
    }

    private func row(_ block: Program.Block) -> some View {
        let isPicked = block.place == presenter.place
        let surface: PlateSurface = isPicked ? .picked : block.place < presenter.place ? .done : .surface
        return Button { presenter.onBlockPressed(block) } label: {
            AdaptiveStack(spacing: Spacing.s) {
                Text(verbatim: block.mesocycle.name).plateFont(.plateTitle).frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: presenter.detail(of: block)).plateFont(.detail).foregroundStyle(surface.softInk)
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.m)
            .frame(maxWidth: .infinity, minHeight: PlateMetrics.actionWide)
            .plateSurface(surface)
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isPicked ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("ProgramStart.block.\(block.place)")
    }
}

extension CoreBuilder {
    func programStartView(router: AnyRouter, delegate: ProgramStartDelegate) -> some View {
        ProgramStartView(presenter: ProgramStartPresenter(
            interactor: interactor, router: CoreRouter(router: router, builder: self), delegate: delegate
        ))
    }
}

extension CoreRouter {
    func showProgramStartView(delegate: ProgramStartDelegate) {
        router.showScreen(.sheetConfig(config: .full)) { router in
            builder.programStartView(router: router, delegate: delegate)
        }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { builder.programStartView(router: $0, delegate: ProgramStartDelegate(macrocycle: .mock)) }
}
