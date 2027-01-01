//
//  YourPlanView.swift
//  Compound
//

import SwiftUI

/// The plan as a sum: what you burn, less what the goal takes, is what you eat. Tap a part to change it.
struct YourPlanView: View {
    @State var presenter: YourPlanPresenter

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlateMetrics.gap) {
                if presenter.stage == .noWeight {
                    YourPlanFirstWeight(presenter: presenter)
                } else if let sum = presenter.sum {
                    content(sum)
                }
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .foregroundStyle(.inkPrimary)
        .background(Color.canvas)
        .navigationTitle(Text(verbatim: presenter.title))
        .navigationSubtitle(Text(verbatim: presenter.subtitle))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if presenter.stage == .plan || presenter.stage == .first {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu { more } label: { Image(systemName: Symbol.more) }.accessibilityLabel("More")
                }
            }
        }
        .footCard(phase: presenter.stage, foldsBesideTab: true, staysWhole: presenter.stage == .proposal) { foot.disabled(presenter.isSaving) }
        .reducedMotionAnimation(.plate, value: presenter.stage)
        .onAppear { presenter.onViewAppear() }
    }

    // MARK: - The sum

    @ViewBuilder
    private func content(_ sum: YourPlanSum) -> some View {
        headline(sum)
        if presenter.stage == .saved { savedNote }
        if presenter.spell != nil, presenter.stage != .saved { spellNote }
        if presenter.isOwn {
            row(String(localized: "Your own numbers"), detail: String(localized: "Only you change them."), symbol: Symbol.edit) {
                presenter.onPartPressed(.own)
            }
        }
        // On a break nothing is taken off, so there is no sum to show.
        if presenter.breakDay == nil { terms(sum) }
        if presenter.stage == .proposal {
            ProgressNote(title: presenter.proposalTitle, detail: presenter.proposalDetail, method: .targetProposal)
        }
        split(sum)
        if presenter.stage != .proposal, !presenter.isOwn { daysRow }
        if presenter.stage == .saved {
            ProgressNote(
                symbol: Symbol.history,
                title: String(localized: "Days gone by keep the target they had"),
                detail: String(localized: "Nothing you hit turns into a miss.")
            )
        } else if presenter.isLearning, presenter.stage != .changed {
            learning
        }
        if presenter.isWeightHidden {
            ProgressNote(
                symbol: Symbol.hidden,
                title: String(localized: "Your weight isn't shown here"),
                detail: String(localized: "We still use it to keep the plan right.")
            )
        }
    }

    @ViewBuilder
    private func split(_ sum: YourPlanSum) -> some View {
        if presenter.isCaloriesOnly {
            row(String(localized: "Show Protein, Carbs and Fat"), detail: String(localized: "They're still worked out."), symbol: Symbol.nutrition) {
                Task { await presenter.onCaloriesOnlyPressed() }
            }
        } else {
            Button { presenter.onPartPressed(presenter.isOwn ? .own : .split) } label: {
                MacroShare(day: presenter.breakDay ?? sum.day).padding(PlateMetrics.padding).plateSurface()
            }
            .buttonStyle(.platePress)
            .accessibilityHint("Changes how it is split")
        }
    }

    private func row(_ title: String, detail: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Spacing.m) {
                Image(systemName: symbol).plateFont(.title).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: title).plateFont(.plateTitle)
                    Text(verbatim: detail).plateFont(.detail).foregroundStyle(.inkSecondary)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(PlateMetrics.padding)
            .plateSurface()
        }
        .buttonStyle(.platePress)
    }

    private var spellNote: some View {
        HStack(spacing: Spacing.m) {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: presenter.spellTitle).plateFont(.plateTitle)
                Text(verbatim: presenter.spellDetail).plateFont(.detail)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            Button("End It") { Task { await presenter.onEndSpellPressed() } }
                .buttonStyle(PickStyle(isPicked: false))
                .disabled(presenter.isSaving)
        }
        .padding(PlateMetrics.padding)
        .plateSurface(.done)
    }

    /// What few people need, and nobody has to look for twice.
    @ViewBuilder
    private var more: some View {
        if presenter.canHaveBiggerDay {
            Button("One Bigger Day", systemImage: Symbol.meal) { presenter.onPartPressed(.bigger) }
        }
        if presenter.canTakeBreak {
            Button("A Break from Losing", systemImage: Symbol.pause) { presenter.onPartPressed(.rest) }
        }
        Button("Your Own Numbers", systemImage: Symbol.edit) { presenter.onPartPressed(.own) }
        Button(presenter.isCaloriesOnly ? "Show Protein, Carbs and Fat" : "Calories Only", systemImage: Symbol.calories) {
            Task { await presenter.onCaloriesOnlyPressed() }
        }
    }

    private func headline(_ sum: YourPlanSum) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(presenter.stage == .first ? "Start with" : "Eat")
                .plateFont(.title)
                .foregroundStyle(.inkSecondary)
            HStack(alignment: .lastTextBaseline, spacing: Spacing.s) {
                Figure(presenter.breakDay.map { presenter.whole($0.calories) } ?? sum.eatKcal.formatted(), font: .hero)
                Spacer(minLength: 0)
                if let before = presenter.eatBeforeKcal {
                    Text("was \(before.formatted())")
                        .plateFont(.detailStrong)
                        .foregroundStyle(.inkSecondary)
                        .fixedSize()
                }
            }
            Text("kcal a day").plateFont(.title)
        }
        .padding(.bottom, Spacing.s)
        .accessibilityElement(children: .combine)
    }

    private func terms(_ sum: YourPlanSum) -> some View {
        let isLarge = dynamicTypeSize.isAccessibilitySize
        let layout = isLarge
            ? AnyLayout(VStackLayout(spacing: PlateMetrics.gap))
            : AnyLayout(HStackLayout(spacing: PlateMetrics.gap))
        return layout {
            SumTerm(
                title: presenter.burnTitle,
                color: .Metric.expenditure,
                figure: sum.burnKcal.formatted(),
                detail: presenter.burnDetail,
                method: presenter.isLearning ? .formulaExpenditure : .adaptiveExpenditure,
                isGuess: presenter.isLearning,
                action: nil
            )
            SumTerm(
                title: presenter.lessTitle(sum),
                color: .Metric.scaleWeight,
                figure: abs(sum.lessKcal).formatted(),
                detail: presenter.lessDetail(sum),
                action: { presenter.onPartPressed(.goal) }
            )
            .accessibilityHint("Changes the goal")
        }
        .fixedSize(horizontal: false, vertical: true)
        .overlay {
            if !isLarge {
                Text(verbatim: sum.lessKcal > 0 ? "−" : sum.lessKcal < 0 ? "+" : "=")
                    .plateFont(.title)
                    .frame(width: 34, height: 34)
                    .background(Color.canvas, in: .circle)
                    .dynamicTypeSize(...DynamicTypeSize.large)
                    .accessibilityHidden(true)
            }
        }
    }

    private var daysRow: some View {
        Button { presenter.onPartPressed(.days) } label: {
            HStack(spacing: Spacing.m) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: presenter.daysTitle).plateFont(.plateTitle)
                    Text(verbatim: presenter.daysDetail).plateFont(.detail).foregroundStyle(.inkSecondary)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                if let days = presenter.shownDays {
                    PlanWeekBars(days: days, high: presenter.highDays, height: 40).accessibilityHidden(true)
                }
            }
            .padding(PlateMetrics.padding)
            .plateSurface()
        }
        .buttonStyle(.platePress)
        .accessibilityHint("Changes the days")
    }

    // MARK: - Saved

    @ViewBuilder
    private var savedNote: some View {
        if let saved = presenter.saved {
            AdaptiveStack(spacing: Spacing.m) {
                HStack(spacing: Spacing.m) {
                    Image(systemName: Symbol.selected).plateFont(.title).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(saved.startsToday ? "Saved, from today" : "Saved for tomorrow").plateFont(.plateTitle)
                        if !saved.startsToday, let before = presenter.eatBeforeKcal {
                            Text("Today stays at \(before.formatted()).").plateFont(.detail)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                if saved.planBefore != nil {
                    Button("Undo") { Task { await presenter.onUndoPressed() } }
                        .buttonStyle(PickStyle(isPicked: false))
                }
            }
            .padding(PlateMetrics.padding)
            .plateSurface(.done)
            if !saved.startsToday {
                Button("Start Today Instead", systemImage: Symbol.calendar) { Task { await presenter.onStartTodayPressed() } }
                    .buttonStyle(PlateCanvasStyle())
            }
        }
    }

    // MARK: - Still learning

    private var learning: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Text("Until it's yours, not an average").plateFont(.plateTitle)
            HStack(spacing: PlateMetrics.gap) {
                count("Days", presenter.learnedDays, of: ExpenditureEngine.Constants.minDays)
                count("Weigh-ins", presenter.learnedWeighIns, of: ExpenditureEngine.Constants.minWeighIns)
            }
            HStack(alignment: .top) {
                Text("Give or take \(presenter.giveOrTakeKcal.formatted()) for now. That's how far off a formula can be.")
                    .plateFont(.detail)
                    .foregroundStyle(.inkSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                MethodInfoButton(.adaptiveExpenditure, color: .inkSecondary)
            }
        }
        .padding(PlateMetrics.padding)
        .plateSurface()
    }

    private func count(_ name: LocalizedStringKey, _ value: Int, of needed: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(name).plateFont(.noteStrong)
            Text(value, format: .number).plateFont(.figureSmall)
            Text("of \(needed)").plateFont(.note).foregroundStyle(.inkSecondary)
        }
        .padding(Spacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface(.canvas, radius: PlateMetrics.keyRadius)
        .accessibilityElement(children: .combine)
    }

    // MARK: - The foot

    @ViewBuilder
    private var foot: some View {
        VStack(spacing: Spacing.m) {
            switch presenter.stage {
            case .noWeight:
                main("That's Me", Symbol.selected) { await presenter.onFirstWeightPressed() }
            case .first:
                Button("Change the Goal", systemImage: Symbol.finish) { presenter.onPartPressed(.goal) }
                    .buttonStyle(.plateQuietWide)
                    .leftOutWhenFolded()
                main("Start with This", Symbol.selected) { await presenter.onSavePressed() }
            case .proposal: proposal
            case .plan:
                if presenter.isLearning {
                    Button("Change the Goal", systemImage: Symbol.finish) { presenter.onPartPressed(.goal) }
                        .buttonStyle(.plateQuietWide)
                        .leftOutWhenFolded()
                    main("Weigh In", Symbol.scaleWeight) { presenter.onWeighInPressed() }
                } else {
                    main("Change the Goal", Symbol.finish) { presenter.onPartPressed(.goal) }
                }
            case .changed:
                HStack(spacing: Spacing.m) {
                    Text(verbatim: presenter.changeWords)
                        .plateFont(.detailStrong)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button("Undo", systemImage: Symbol.undo) { Task { await presenter.onUndoPressed() } }
                        .buttonStyle(PickStyle(isPicked: false, isOnCanvas: false))
                }
                .leftOutWhenFolded()
                main("Save, from Tomorrow", Symbol.selected) { await presenter.onSavePressed() }
            case .saved:
                main("Done", Symbol.selected) { presenter.onDonePressed() }
            }
        }
    }

    @ViewBuilder
    private var proposal: some View {
        if let before = presenter.eatBeforeKcal, let sum = presenter.sum {
            Button("Keep \(before.formatted())", systemImage: Symbol.close) { presenter.onProposalKept() }
                .buttonStyle(.plateQuietWide)
            main("Eat \(sum.eatKcal.formatted()), from Tomorrow", Symbol.selected) { await presenter.onProposalAccepted() }
        }
    }

    private func main(_ title: LocalizedStringKey, _ symbol: String, action: @escaping @MainActor () async -> Void) -> some View {
        Button(title, systemImage: symbol) { Task { await action() } }
            .buttonStyle(.platePrimaryWide)
    }
}

/// Everything is worked out from a weight, so it comes first.
private struct YourPlanFirstWeight: View {
    @Bindable var presenter: YourPlanPresenter

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text("First, what do you weigh?").plateFont(.figureSmall)
            Text("Everything here is worked out from it. An old figure will do to start.")
                .plateFont(.detail)
                .foregroundStyle(.inkSecondary)
            Figure(presenter.firstWeight.formatted(.number.precision(.fractionLength(1))), unit: presenter.unit.abbreviation, font: .hero)
                .padding(.top, Spacing.xl)
            Ruler(String(localized: "Weight"), value: $presenter.firstWeight, scale: .bodyWeight) { value in
                "\(value.formatted(.number.precision(.fractionLength(1)))) \(presenter.unit.abbreviation)"
            }
        }
        .padding(.top, Spacing.xl)
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.yourPlanView(router: router, delegate: YourPlanDelegate())
    }
}
