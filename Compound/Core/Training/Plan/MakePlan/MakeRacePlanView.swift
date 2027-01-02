//
//  MakeRacePlanView.swift
//  Compound
//

import SwiftUI

struct MakeRacePlanView: View {
    @State var presenter: MakeRacePlanPresenter

    var body: some View {
        PlanPage(title: "", subtitle: "") {
            if presenter.step != .summary { StepDots(done: presenter.step.rawValue + 1) }
            switch presenter.step {
            case .races: RacesStep(presenter: presenter)
            case .now: NowStep(presenter: presenter)
            case .days: DaysStep(presenter: presenter)
            case .you: YouStep(presenter: presenter)
            case .summary: SummaryStep(presenter: presenter)
            }
        }
        // Each step starts at its top.
        .id(presenter.step)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                if presenter.step == .races || presenter.step == .summary {
                    Button(role: .close) { presenter.onClosePressed() }
                } else {
                    Button("Back", systemImage: Symbol.back) { presenter.onBackPressed() }
                }
            }
        }
        .footActions { foot }
        .interactiveDismissDisabled(presenter.hasChanges)
        .sheet(item: $presenter.raceDraft) { draft in
            RaceSheet(draft: draft, dates: presenter.raceDates, onDone: presenter.onRaceDone, onRemove: presenter.onRaceRemoved)
        }
        .onAppear { presenter.onViewAppear() }
    }

    @ViewBuilder
    private var foot: some View {
        if presenter.step == .summary {
            PlateButtonPair {
                Button("Save Plan", systemImage: Symbol.selected) { Task { await presenter.onSavePressed() } }
                    .buttonStyle(.platePrimaryWide)
                    .disabled(!presenter.canGoOn)
                Button("Answers") { presenter.onAnswersPressed() }.buttonStyle(.plateQuietWide).disabled(presenter.isSaving)
            }
        } else {
            Button(presenter.step == .you ? "See My Plan" : "Next", systemImage: Symbol.nextField) { presenter.onNextPressed() }
                .buttonStyle(.platePrimaryWide)
                .disabled(!presenter.canGoOn)
        }
    }
}

private struct StepDots: View {
    let done: Int

    private static let height: CGFloat = 5

    var body: some View {
        HStack(spacing: Spacing.xs) {
            ForEach(0..<MakeRacePlanPresenter.Step.asked, id: \.self) { step in
                Capsule().fill(step < done ? Color.accentColor : .quietFill).frame(height: Self.height)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Step \(done) of \(MakeRacePlanPresenter.Step.asked)"))
    }
}

/// A question on a plate, with its answer under it.
private struct AnswerPlate<Content: View>: View {
    let title: String
    var detail: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: title).plateFont(.plateTitle).accessibilityAddTraits(.isHeader)
                if let detail { Text(verbatim: detail).plateFont(.note).foregroundStyle(.inkSecondary) }
            }
            content
        }
        .padding(Spacing.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface()
    }
}

// MARK: - The races

private struct RacesStep: View {
    @Bindable var presenter: MakeRacePlanPresenter

    var body: some View {
        StageTitle(title: String(localized: "What are you training for?"))
        VStack(spacing: Spacing.s) {
            ChoiceRow(
                title: String(localized: "plan.for.race", defaultValue: "A race"), detail: String(localized: "The plan is built back from race day"),
                symbol: Symbol.race, isPicked: presenter.isForRace
            ) { presenter.onForRacePressed(true) }
            ChoiceRow(
                title: String(localized: "No race"), detail: String(localized: "A year of training, week by week"), symbol: Symbol.calendar,
                isPicked: !presenter.isForRace
            ) { presenter.onForRacePressed(false) }
        }
        if presenter.isForRace { races } else { withoutRace }
    }

    @ViewBuilder
    private var races: some View {
        if !presenter.races.isEmpty {
            PlateRows {
                ForEach(presenter.races, id: \.self) { race in
                    TapRow(
                        title: race.distance.title, detail: presenter.wording.fullDate(race.day), value: race.priority.title, symbol: Symbol.race
                    ) { presenter.onRacePressed(race) }
                }
            }
        }
        Button("Add a Race", systemImage: Symbol.add) { presenter.onAddRacePressed() }.buttonStyle(.plateQuietWide)
        ProgressNote(
            symbol: Symbol.info, title: String(localized: "Main, or on the way"),
            detail: String(localized: "A race on the way gets a short rest before it, not a full build.")
        )
    }

    @ViewBuilder
    private var withoutRace: some View {
        AnswerPlate(title: String(localized: "Your sports"), detail: String(localized: "Your lifting stays in your program")) {
            FlowLayout(spacing: Spacing.s) {
                ForEach(PlanSport.allCases, id: \.self) { sport in
                    Button(sport.title) { presenter.onSportPressed(sport) }
                        .buttonStyle(PickStyle(isPicked: presenter.sports.contains(sport), isOnCanvas: false))
                }
            }
        }
        VStack(spacing: Spacing.s) {
            ChoiceRow(
                title: String(localized: "Build up"), detail: String(localized: "Grow to the most you can give, then stay there"),
                symbol: Symbol.goHigher, isPicked: !presenter.isSteady
            ) { presenter.onSteadyPressed(false) }
            ChoiceRow(
                title: String(localized: "Stay where I am"), detail: String(localized: "The same hours every week, with easier weeks"),
                symbol: Symbol.hold, isPicked: presenter.isSteady
            ) { presenter.onSteadyPressed(true) }
        }
    }
}

private struct RaceSheet: View {
    @State var draft: MakeRacePlanPresenter.RaceDraft
    let dates: ClosedRange<Date>
    let onDone: (MakeRacePlanPresenter.RaceDraft) -> Void
    let onRemove: (MakeRacePlanPresenter.RaceDraft) -> Void

    var body: some View {
        SheetFrame(detents: [.large]) {
            SheetTitle(title: draft.original == nil ? String(localized: "Add a race") : String(localized: "Change this race"))
            FlowLayout(spacing: Spacing.s) {
                ForEach(RaceDistance.allCases, id: \.self) { distance in
                    Button(distance.title) { draft.distance = distance }.buttonStyle(PickStyle(isPicked: draft.distance == distance))
                }
            }
            DatePicker("Race day", selection: $draft.date, in: dates, displayedComponents: .date)
                .plateFont(.plateTitle)
                .padding(Spacing.l)
                .plateSurface()
            ForEach(RacePriority.allCases, id: \.self) { priority in
                ChoiceRow(
                    title: priority.title, detail: priority.detail, symbol: symbol(priority), isPicked: draft.priority == priority
                ) { draft.priority = priority }
            }
            if draft.original != nil {
                Button("Take It Out", systemImage: Symbol.delete, role: .destructive) { onRemove(draft) }.buttonStyle(.plateQuietWide)
            }
        }
        .footAction(draft.original == nil ? String(localized: "Add It") : String(localized: "Done"), symbol: Symbol.selected) { onDone(draft) }
    }

    private func symbol(_ priority: RacePriority) -> String {
        switch priority {
        case .main: Symbol.peak
        case .eased: Symbol.race
        case .training: Symbol.cardio
        }
    }
}

// MARK: - Training now

private struct NowStep: View {
    @Bindable var presenter: MakeRacePlanPresenter

    var body: some View {
        StageTitle(title: String(localized: "Your training now"))
        StageMessage(String(localized: "The first week starts from here, not from a table."))
        AnswerPlate(
            title: String(localized: "A usual week"),
            detail: presenter.sportsDetail
        ) {
            HoursStepper(
                minutes: presenter.input.usualMinutes, wording: presenter.wording, title: String(localized: "A usual week"),
                canStep: presenter.canStepUsual, onStep: presenter.onUsualStep
            )
        }
        if !presenter.isSteady {
            AnswerPlate(title: String(localized: "The most you can give"), detail: String(localized: "In your biggest week")) {
                HoursStepper(
                    minutes: presenter.input.mostMinutes, wording: presenter.wording, title: String(localized: "The most you can give"),
                    canStep: { $0 > 0 ? presenter.canStepMost($0) : presenter.input.mostMinutes > presenter.input.usualMinutes },
                    onStep: presenter.onMostStep
                )
            }
        }
        PlateRows(title: String(localized: "Your longest in the last month")) {
            ForEach(presenter.sports, id: \.self) { sport in
                StepRow(
                    title: "\(sport.title), \(presenter.wording.hours(presenter.input.longest[sport]))",
                    canDecrease: presenter.canStepLongest(sport, -1), canIncrease: presenter.canStepLongest(sport, 1)
                ) { presenter.onLongestStep(sport, $0) }
            }
        }
        .buttonRepeatBehavior(.enabled)
        if presenter.offersCrossTraining {
            Toggle("Keep some riding and swimming", isOn: $presenter.crossTrains)
                .plateFont(.plateTitle)
                .padding(Spacing.l)
                .plateSurface()
        }
    }
}

private struct HoursStepper: View {
    let minutes: Int
    let wording: PlanWording
    let title: String
    let canStep: (Int) -> Bool
    let onStep: (Int) -> Void

    var body: some View {
        HStack(spacing: Spacing.s) {
            Button("Less", systemImage: Symbol.decrease) { onStep(-1) }.disabled(!canStep(-1))
            Figure(wording.hours(minutes), unit: String(localized: "hours"), font: .figure)
                .contentTransition(.numericText())
                .frame(maxWidth: .infinity)
            Button("More", systemImage: Symbol.add) { onStep(1) }.disabled(!canStep(1))
        }
        .buttonStyle(PlateRoundStyle())
        .buttonRepeatBehavior(.enabled)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityValue(Text(verbatim: wording.spoken(minutes)))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onStep(1)
            case .decrement: onStep(-1)
            @unknown default: break
            }
        }
        .sensoryFeedback(.selection, trigger: minutes)
    }
}

// MARK: - The days

private struct DaysStep: View {
    let presenter: MakeRacePlanPresenter

    var body: some View {
        StageTitle(title: String(localized: "Your days"))
        StageMessage(String(localized: "Pick what your week can hold."))
        ForEach(presenter.dayUses, id: \.self) { use in
            AnswerPlate(title: title(use), detail: use == .lift ? String(localized: "Your program still says what you lift") : nil) {
                HStack(spacing: Spacing.xs) {
                    ForEach(presenter.weekdays, id: \.self) { day in dayButton(day, use) }
                }
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            }
        }
    }

    private func dayButton(_ day: Int, _ use: MakeRacePlanPresenter.DayUse) -> some View {
        let isPicked = presenter.days(use).contains(day)
        return Button { presenter.onDayPressed(day, use) } label: {
            Text(verbatim: presenter.letter(day))
                .plateFont(.detailStrong)
                .foregroundStyle(isPicked ? Color.onAccent : .inkPrimary)
                .frame(maxWidth: .infinity, minHeight: PlateMetrics.target)
                .background(isPicked ? Color.accentColor : .quietFill, in: .capsule)
        }
        .buttonStyle(.platePress)
        .accessibilityLabel(Text(verbatim: presenter.name(day)))
        .accessibilityAddTraits(isPicked ? .isSelected : [])
    }

    private func title(_ use: MakeRacePlanPresenter.DayUse) -> String {
        switch use {
        case .longRide: String(localized: "Long ride")
        case .longRun: String(localized: "Long run")
        case .pool: String(localized: "plan.days.pool", defaultValue: "Pool")
        case .lift: String(localized: "plan.days.lifting", defaultValue: "Lifting")
        case .rest: String(localized: "Rest")
        }
    }
}

// MARK: - About you

private struct YouStep: View {
    let presenter: MakeRacePlanPresenter

    var body: some View {
        let input = presenter.input
        StageTitle(title: String(localized: "About you"))
        StageMessage(String(localized: "These answers change how fast it builds."))
        if presenter.isForRace {
            AnswerPlate(title: String(localized: "What you want from race day")) {
                picks([
                    pick(String(localized: "To finish"), input.goal == .finish) { presenter.onGoalPressed(.finish) },
                    pick(String(localized: "A time"), input.goal == .time) { presenter.onGoalPressed(.time) }
                ])
            }
            AnswerPlate(title: String(localized: "Raced this distance before?")) { yesOrNo(input.racedBefore, presenter.onRacedBeforePressed) }
        } else {
            AnswerPlate(title: String(localized: "What you want from it")) {
                picks([
                    pick(String(localized: "To feel fit"), input.goal == .finish) { presenter.onGoalPressed(.finish) },
                    pick(String(localized: "To get faster"), input.goal == .time) { presenter.onGoalPressed(.time) }
                ])
            }
        }
        AnswerPlate(
            title: String(localized: "Anything to be careful with?"),
            detail: String(localized: "It holds that sport where it is, and keeps it easy")
        ) {
            picks(presenter.sports.map { sport in
                pick(sport.title, input.careful.contains(sport)) { presenter.onCarefulPressed(sport) }
            })
        }
        AnswerPlate(title: String(localized: "Coming back from a break?")) { yesOrNo(input.afterBreak, presenter.onAfterBreakPressed) }
        if presenter.sports.count > 1 {
            AnswerPlate(
                title: presenter.keepsAllThree ? String(localized: "Your weakest of the three") : String(localized: "Your weaker of the two"),
                detail: String(localized: "It gets a little more of the week")
            ) {
                picks(presenter.sports.map { sport in
                    pick(sport.title, input.weakSport == sport) { presenter.onWeakSportPressed(sport) }
                } + [pick(String(localized: "plan.weakest.none", defaultValue: "None"), input.weakSport == nil) { presenter.onWeakSportPressed(nil) }])
            }
        }
    }

    private struct Pick: Identifiable {
        let id: String
        let isPicked: Bool
        let action: () -> Void
    }

    private func pick(_ title: String, _ isPicked: Bool, _ action: @escaping () -> Void) -> Pick {
        Pick(id: title, isPicked: isPicked, action: action)
    }

    private func picks(_ picks: [Pick]) -> some View {
        FlowLayout(spacing: Spacing.s) {
            ForEach(picks) { pick in
                Button(pick.id, action: pick.action).buttonStyle(PickStyle(isPicked: pick.isPicked, isOnCanvas: false))
            }
        }
    }

    private func yesOrNo(_ isYes: Bool, _ onPick: @escaping (Bool) -> Void) -> some View {
        picks([pick(String(localized: "Yes"), isYes) { onPick(true) }, pick(String(localized: "No"), !isYes) { onPick(false) }])
    }
}

// MARK: - The plan they give

private struct SummaryStep: View {
    let presenter: MakeRacePlanPresenter

    var body: some View {
        if let season = presenter.season, let first = season.weeks.first, let biggest = presenter.biggest {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text("Here’s your plan").plateFont(.detailStrong).foregroundStyle(.inkSecondary)
                StageTitle(title: presenter.weeksWords)
                Text(verbatim: presenter.hoursWords).plateFont(.body).foregroundStyle(.inkSecondary)
            }
            SeasonBars(weeks: season.weeks, races: season.mainRaces, picked: nil, wording: presenter.wording)
            PlateRows {
                ValueRow(
                    name: String(localized: "First week"), detail: presenter.wording.fullDate(first.monday), value: presenter.wording.hours(first.minutes)
                )
                ValueRow(
                    name: String(localized: "Biggest week"), detail: String(localized: "Week \(biggest.number)"),
                    value: presenter.wording.hours(biggest.minutes)
                )
                if presenter.longest(.ride) > 0 {
                    ValueRow(name: String(localized: "Longest ride"), value: presenter.wording.hours(presenter.longest(.ride)))
                }
                if presenter.longest(.run) > 0 {
                    ValueRow(name: String(localized: "Longest run"), value: presenter.wording.hours(presenter.longest(.run)))
                }
            }
            if !presenter.isForRace {
                ProgressNote(
                    symbol: Symbol.calendar, title: String(localized: "It runs for a year"),
                    detail: String(localized: "Change it, stop it or add a race whenever you like.")
                )
            }
        } else {
            StageTitle(title: String(localized: "No plan fits yet"))
        }
        ForEach(presenter.warnings) { warning in
            ProgressNote(symbol: Symbol.warning, title: warning.title, detail: warning.detail, isWarning: true)
        }
        if !presenter.isNew {
            ProgressNote(
                symbol: Symbol.history, title: String(localized: "The weeks behind you stay"),
                detail: String(localized: "This plan takes over from its first week.")
            )
        }
        ProgressNote(
            title: String(localized: "Written by fixed rules"),
            detail: String(localized: "The same answers always give the same plan."),
            method: presenter.isForRace ? .racePlan : .planWithoutRace
        )
    }
}

#Preview("Changing the answers") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { builder.makeRacePlanView(router: $0) }
}
