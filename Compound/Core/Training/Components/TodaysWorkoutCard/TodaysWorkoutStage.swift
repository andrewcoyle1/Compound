//
//  TodaysWorkoutStage.swift
//  Compound
//
//  Today's workout on Today's stage: the one to start, what it came to once it is done, or a rest day.
//

import SwiftUI

struct TodaysWorkoutCardDelegate {
    /// The workout finished today, the program's or another.
    var session: WorkoutSessionModel?
    /// Everything today asked for is done, and the title says so.
    var isDayComplete = false
    /// What "Not Today" does after a long gap. Nil when there wasn't one, or it was already said.
    var onNotToday: (() -> Void)?
    /// What comes after the workout was put off until tomorrow.
    var onPutOff: () -> Void = { }
}

struct TodaysWorkoutStage: View {

    @State var presenter: TodaysWorkoutCardPresenter
    let delegate: TodaysWorkoutCardDelegate

    @Environment(\.ownExerciseMuscles) private var ownExerciseMuscles
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if let session = delegate.session {
                doneStage(session)
            } else if presenter.isTodayRestDay {
                restStage
            } else if presenter.lightDay == .asked {
                // Settled already, so nothing is asked again.
                startStage
            } else if let onNotToday = delegate.onNotToday, presenter.canStart, !presenter.isUnderWay {
                lateStage(.comeback, onNotToday: onNotToday)
            } else if presenter.agenda?.isLate == true, presenter.canStart, !presenter.isUnderWay {
                lateStage(.missed) { presenter.onPutOffPressed(delegate.onPutOff) }
            } else {
                startStage
            }
        }
        // Again whenever today's workout changes: after a finish, a skip or a new block, or made lighter.
        .task(id: presenter.targetsKey) {
            await presenter.loadTargets()
        }
        // A watch hands the night over some time after waking, so it is read each time the app comes back.
        .task(id: scenePhase) {
            if scenePhase == .active { await presenter.loadLastNight() }
        }
    }

    // MARK: - To start

    private var startStage: some View {
        Stage {
            Button {
                presenter.onTodaysWorkoutPressed()
            } label: {
                StageTitle(
                    title: presenter.stageTitle,
                    lines: presenter.stageLines,
                    imageName: presenter.stagePicture.imageName,
                    focus: presenter.stagePicture.focus
                )
            }
            .buttonStyle(.platePress)
            .accessibilityHint("Opens today's workout")
            if let opening = presenter.openingText {
                StageMessage(opening)
            }
        } actions: {
            if let night = presenter.shortNight {
                VStack(spacing: Spacing.m) {
                    ShortNightLine(night: night) { presenter.onShortNightPressed(night) }
                    PlateButtonPair { startButtons }
                }
            } else if presenter.showsLighterTip {
                VStack(spacing: Spacing.m) {
                    TipPlate(tip: LighterDayTip(), pointsAt: .trailingButton)
                    PlateButtonPair { startButtons }
                }
            } else {
                startButtons
            }
        }
        .onChange(of: presenter.isLighterTipDue, initial: true) { presenter.updateLighterTip() }
    }

    @ViewBuilder private var startButtons: some View {
        Button(presenter.isUnderWay ? "Resume Workout" : "Start Workout", systemImage: Symbol.start) {
            presenter.onStageStartPressed()
        }
        .buttonStyle(.platePrimaryStage)
        .disabled(!presenter.canStart)
        .accessibilityIdentifier("TodaysWorkoutCard.start")
        if presenter.canStart, !presenter.isUnderWay {
            if presenter.lightDay == .asked {
                Button("Do All of It") { presenter.onDoAllOfItPressed() }
                    .buttonStyle(.plateQuietStage)
                    .accessibilityIdentifier("TodaysWorkoutCard.doAll")
            } else {
                Button("Not Feeling It?") { presenter.onShorterPressed(onPutOff: delegate.onPutOff) }
                    .buttonStyle(.plateQuietStage)
                    .accessibilityHint("Lighter, ten minutes, another day, or skip it")
                    .accessibilityIdentifier("TodaysWorkoutCard.shorter")
            }
        }
    }

    // MARK: - After a gap

    /// Ten days with nothing gets a hello. A picked day that got away gets only what is next.
    private enum Gap { case comeback, missed }

    private func lateStage(_ gap: Gap, onNotToday: @escaping () -> Void) -> some View {
        let name = presenter.todaysWorkoutTemplate?.name ?? ""
        return Stage {
            Button {
                presenter.onTodaysWorkoutPressed()
            } label: {
                StageTitle(
                    title: gap == .comeback ? String(localized: "Good to See You") : name,
                    lines: [gap == .comeback ? name : String(localized: "still next"), String(localized: "where you left it")],
                    imageName: presenter.stagePicture.imageName,
                    focus: presenter.stagePicture.focus,
                    isShort: true
                )
            }
            .buttonStyle(.platePress)
            .accessibilityHint("Opens today's workout")
        } actions: {
            VStack(spacing: Spacing.m) {
                if let night = presenter.shortNight {
                    ShortNightLine(night: night) { presenter.onShortNightPressed(night) }
                }
                if presenter.offersSmallStart {
                    HStack(spacing: Spacing.s) {
                        ChoicePlate(
                            title: gap == .comeback ? String(localized: "Just a Start") : String(localized: "10 Minutes"),
                            detail: gap == .comeback ? presenter.smallStartText : presenter.tenMinutesText,
                            isOnStage: true,
                            isPicked: presenter.startsSmall
                        ) { presenter.startsSmall = true }
                        ChoicePlate(
                            title: String(localized: "All of It"),
                            detail: presenter.wholeWorkoutText,
                            isOnStage: true,
                            isPicked: !presenter.startsSmall
                        ) { presenter.startsSmall = false }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                PlateButtonPair {
                    Button(startTitle(gap), systemImage: Symbol.start) {
                        presenter.onComebackStartPressed()
                    }
                    .buttonStyle(.platePrimaryStage)
                    .accessibilityHint(startsShort ? Text("Does the first set of up to four exercises") : Text(verbatim: ""))
                    Button("Not Today", action: onNotToday)
                        .buttonStyle(.plateQuietStage)
                }
            }
        }
    }

    private var startsShort: Bool { presenter.offersSmallStart && presenter.startsSmall }

    private func startTitle(_ gap: Gap) -> String {
        guard startsShort else { return String(localized: "Start Workout") }
        return gap == .comeback ? String(localized: "Start Small") : String(localized: "Start 10 Minutes")
    }

    // MARK: - Done

    private func doneStage(_ session: WorkoutSessionModel) -> some View {
        let result = presenter.result(of: session)
        return Stage {
            Button {
                presenter.onSessionPressed(session)
            } label: {
                StageTitle(
                    title: delegate.isDayComplete ? String(localized: "Day Complete") : session.name,
                    lines: [delegate.isDayComplete ? session.name : String(localized: "Completed today")],
                    imageName: result.imageName,
                    focus: ownExerciseMuscles.first(in: session),
                    isShort: true
                )
            }
            .buttonStyle(.platePress)
            .accessibilityHint("Opens today's workout")
            HStack(alignment: .top, spacing: Spacing.m) {
                ForEach(result.figures) { figure in
                    VStack(alignment: .leading, spacing: 0) {
                        Figure(figure.value, unit: figure.unit, font: .figure)
                        Text(verbatim: figure.name)
                            .plateFont(.note)
                            .foregroundStyle(.inkSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
            }
            if let record = result.record {
                HStack(spacing: Spacing.s) {
                    Image(systemName: Symbol.personalRecord)
                        .accessibilityHidden(true)
                    Text(verbatim: record)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                }
                .plateFont(.detailStrong)
                .padding(Spacing.m)
                .frame(maxWidth: .infinity, alignment: .leading)
                .plateSurface(.hue(.personalRecord), radius: Radius.l)
                .shines(true, radius: Radius.l)
            }
        } actions: {
            Button("See the Workout") {
                presenter.onSessionPressed(session)
            }
            .buttonStyle(.plateQuietWide)
        }
    }

    // MARK: - Rest

    private var restStage: some View {
        Stage {
            StageTitle(title: delegate.isDayComplete ? String(localized: "Day Complete") : String(localized: "Rest Day"))
            StageMessage(String(localized: "Recovery is part of the process."))
        } actions: {
            if let name = presenter.nextWorkoutName {
                Button("Start \(name) Instead") {
                    presenter.onStartPressed()
                }
                .buttonStyle(.plateQuietWide)
                .accessibilityHint("Trains today and marks the rest day skipped")
            }
        }
    }
}

extension CoreBuilder {
    func todaysWorkoutStage(router: AnyRouter, delegate: TodaysWorkoutCardDelegate) -> some View {
        TodaysWorkoutStage(
            presenter: TodaysWorkoutCardPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            delegate: delegate
        )
    }
}

#Preview("To start") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        StageScreen {
            builder.todaysWorkoutStage(router: router, delegate: TodaysWorkoutCardDelegate())
        } under: { }
    }
}

#Preview("After ten days") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        StageScreen {
            builder.todaysWorkoutStage(router: router, delegate: TodaysWorkoutCardDelegate(onNotToday: { }))
        } under: {
            ComebackPlate(comeback: .mock, bestStreak: 9)
        }
    }
}

#Preview("Done") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        StageScreen {
            builder.todaysWorkoutStage(router: router, delegate: TodaysWorkoutCardDelegate(session: .mock))
        } under: { }
    }
}
