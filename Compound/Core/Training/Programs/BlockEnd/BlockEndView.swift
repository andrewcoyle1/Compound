//
//  BlockEndView.swift
//  Compound
//

import SwiftUI

/// A block, or a whole plan, that is done: its rounds as the plates on a bar, and what moved.
struct BlockEndView: View {
    @State var presenter: BlockEndPresenter

    private static let plate: CGFloat = 160

    @Environment(\.ownExerciseMuscles) private var ownExerciseMuscles

    var body: some View {
        PlanPage(title: presenter.title, subtitle: presenter.dates) {
            if let ended = presenter.ended {
                PressedPlate(count: ended.block.done, word: String(localized: "workouts"), size: Self.plate)
                    .spinsToRest(presenter.isNew)
                    .burstsPlates(presenter.isNew, after: SpinningPlate.length)
                    .id(presenter.isNew)
                    .frame(maxWidth: .infinity)
                    .accessibilityHidden(true)
                if presenter.showsWholePlan {
                    wholePlan(ended)
                } else {
                    oneBlock(ended.block)
                }
                moved
            } else {
                EmptyPlate(title: String(localized: "Nothing Is Waiting"), detail: String(localized: "What comes next is picked already."))
            }
        }
        .footCard(phase: presenter.ended == nil, foldsBesideTab: true, staysWhole: presenter.ended == nil) {
            if presenter.ended != nil {
                Button("See What's Next", systemImage: Symbol.nextField) { presenter.onNextPressed() }
                    .buttonStyle(.platePrimaryWide)
                    .accessibilityIdentifier("BlockEnd.next")
            }
        }
        .onAppear { presenter.onViewAppear() }
    }

    @ViewBuilder
    private func oneBlock(_ block: FinishedBlock) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Figure(block.done.formatted(), unit: String(localized: "of \(block.planned) workouts"), font: .hero, unitColor: .inkPrimary)
            Text(verbatim: presenter.remark).plateFont(.detailStrong).foregroundStyle(.inkSecondary)
        }
        LoadedBar(plates: LoadedBar.Plate.plates(of: block), picked: presenter.round) { presenter.onRoundPressed($0) }
            .padding(.vertical, Spacing.s)
    }

    @ViewBuilder
    private func wholePlan(_ ended: EndedBlock) -> some View {
        let rounds = ended.blocks.reduce(0) { $0 + $1.rounds.count }
        Figure(rounds.formatted(), unit: String(localized: "rounds, \(String(localized: "\(ended.blocks.count) blocks"))"), font: .hero, unitColor: .inkPrimary)
        ForEach(ended.blocks) { block in
            BlockBarCard(title: block.name, detail: String(localized: "\(block.done) of \(block.planned)"), block: block)
        }
    }

    @ViewBuilder
    private var moved: some View {
        let lifts = presenter.shownLifts.prefix(6)
        if !lifts.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text("What Moved").plateFont(.title).accessibilityAddTraits(.isHeader)
                Text("Your heaviest set, the first time and the last").plateFont(.note).foregroundStyle(.inkSecondary)
            }
            .padding(.top, Spacing.s)
            PlateGrid {
                ForEach(lifts) { lift in
                    let unit = presenter.unit(for: lift)
                    let figure = BlockWords.figure(lift.last, unit: unit)
                    ArtPlate(
                        title: lift.name,
                        figure: figure.value,
                        unit: figure.unit,
                        detail: BlockWords.change(lift, unit: unit),
                        imageName: Constants.exerciseImageName(for: lift.name),
                        focus: ownExerciseMuscles[lift.id]
                    )
                }
            }
        }
    }
}

/// A finished block on a plate of its own: its name, its bar and one line.
struct BlockBarCard: View {
    let title: String
    let detail: String
    let block: FinishedBlock
    var line: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: title).plateFont(.title).accessibilityAddTraits(.isHeader)
                Spacer(minLength: Spacing.s)
                Text(verbatim: detail).plateFont(.detailStrong).foregroundStyle(.inkSecondary)
            }
            LoadedBar(plates: LoadedBar.Plate.plates(of: block), height: 110)
            if let line { Text(verbatim: line).plateFont(.detail).foregroundStyle(.inkSecondary) }
        }
        .padding(Spacing.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface()
    }
}

#Preview("Block done") {
    let container = DevPreview.shared.container()
    RouterView { router in
        CoreBuilder(interactor: CoreInteractor(container: container)).blockEndView(router: router)
    }
}
