//
//  BlockNextView.swift
//  Compound
//

import SwiftUI

/// What comes after a block: one thing ready to start, the others under it. Once started, the first
/// workout of it, which waits as long as it needs to.
struct BlockNextView: View {
    @State var presenter: BlockEndPresenter

    var body: some View {
        PlanPage(title: title, subtitle: subtitle) {
            if let started = presenter.started {
                begun(started)
            } else {
                picking
            }
        }
        .footCard(phase: presenter.started == nil, foldsBesideTab: true) { foot }
        .reducedMotionAnimation(.plate, value: presenter.choice)
        .reducedMotionAnimation(.plate, value: presenter.started == nil)
    }

    private var title: String {
        presenter.started == nil ? String(localized: "What's Next") : String(localized: "You're Set")
    }

    private var subtitle: String {
        guard let ended = presenter.ended else { return "" }
        return String(localized: "after \(presenter.showsWholePlan ? ended.macrocycle.name : ended.block.name)")
    }

    // MARK: - Picking

    @ViewBuilder
    private var picking: some View {
        if let upcoming = presenter.upcoming {
            VStack(alignment: .leading, spacing: 0) {
                Figure(
                    max(upcoming.numMicrocycles, 1).formatted(),
                    unit: upcoming.numMicrocycles > 1
                        ? String(localized: "rounds of \(upcoming.name)") : String(localized: "round of \(upcoming.name)"),
                    font: .hero,
                    unitColor: .inkPrimary
                )
                Text("\(upcoming.workoutTemplates.count { !$0.exercises.isEmpty }) workouts each")
                    .plateFont(.detailStrong)
                    .foregroundStyle(.inkSecondary)
            }
            LoadedBar(plates: LoadedBar.Plate.plates(of: upcoming)).padding(.vertical, Spacing.s)
        }
        VStack(spacing: PlateMetrics.gap) {
            ForEach(presenter.choices, id: \.self) { choice in
                ChoiceRow(
                    title: presenter.title(of: choice),
                    detail: presenter.detail(of: choice),
                    symbol: presenter.symbol(of: choice),
                    isPicked: presenter.choice == choice
                ) { presenter.onChoicePressed(choice) }
            }
        }
        if let until = presenter.restsUntil {
            ProgressNote(
                symbol: Symbol.rest,
                title: String(localized: "Resting until \(until.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))"),
                detail: String(localized: "Start sooner whenever you like.")
            )
        }
        if presenter.choice == .easyRound {
            ProgressNote(
                symbol: Symbol.info,
                title: String(localized: "Then it's your pick again"),
                detail: String(localized: "What comes next still waits for you after the easy round.")
            )
        }
    }

    // MARK: - Started

    @ViewBuilder
    private func begun(_ started: BlockEndPresenter.Started) -> some View {
        if let next = presenter.nextUp {
            Figure(next.round.formatted(), unit: String(localized: "of \(String(localized: "\(next.rounds) rounds"))"), font: .hero, unitColor: .inkPrimary)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text("Next up").plateFont(.detailStrong).foregroundStyle(.inkSecondary)
                Text(verbatim: next.name).plateFont(.title)
                if let opening = next.opening { Text(verbatim: opening).plateFont(.detail).foregroundStyle(.inkSecondary) }
            }
            .padding(Spacing.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .plateSurface()
            .accessibilityElement(children: .combine)
            ProgressNote(
                symbol: Symbol.duration,
                title: String(localized: "It waits for you"),
                detail: String(localized: "Start it today or next week. Nothing is missed.")
            )
        } else if started.after.status == .ended {
            ProgressNote(
                symbol: Symbol.pause,
                title: String(localized: "No plan for now"),
                detail: String(localized: "Pick a workout whenever you train. Your plans are in the library when you want one.")
            )
        }
    }

    // MARK: - The foot

    @ViewBuilder
    private var foot: some View {
        if presenter.started == nil {
            VStack(spacing: Spacing.s) {
                Button { Task { await presenter.onStartPressed() } } label: {
                    Label { Text(verbatim: presenter.startTitle) } icon: { Image(systemName: Symbol.selected) }
                }
                .buttonStyle(.platePrimaryWide)
                .disabled(presenter.isStarting || presenter.choice == nil)
                .accessibilityIdentifier("BlockNext.start")
                if presenter.restsUntil == nil {
                    Button("Take a Break First") { presenter.onBreakFirstPressed() }
                        .buttonStyle(.plateQuietWide)
                        .leftOutWhenFolded()
                }
            }
        } else {
            PlateButtonPair {
                if presenter.canUndo {
                    Button("Undo", systemImage: Symbol.undo) { Task { await presenter.onUndoPressed() } }
                        .buttonStyle(.plateQuietWide)
                        .disabled(presenter.isStarting)
                        .leftOutWhenFolded()
                }
                Button("Done", systemImage: Symbol.selected) { presenter.onDonePressed() }
                    .buttonStyle(.platePrimaryWide)
            }
        }
    }
}
