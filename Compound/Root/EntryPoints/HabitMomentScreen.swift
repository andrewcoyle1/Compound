//
//  HabitMomentScreen.swift
//  Compound
//
//  The training habit loop's screens, for screenshots and previews. The days are set on the mock account.
//

import SwiftUI

/// Named by the launch argument that opens it, which `scripts/screenshots.sh` finds here.
enum HabitMoment: String, CaseIterable {
    case offer = "STARTSCREEN_HABIT_OFFER"
    case when = "STARTSCREEN_HABIT_WHEN"
    case queue = "STARTSCREEN_HABIT_QUEUE"
    case cueWords = "STARTSCREEN_HABIT_CUE_WORDS"
    case who = "STARTSCREEN_HABIT_WHO"
    case wrongTime = "STARTSCREEN_HABIT_WRONG_TIME"
    case today = "STARTSCREEN_HABIT_TODAY"
    case late = "STARTSCREEN_HABIT_LATE"
    case shorter = "STARTSCREEN_HABIT_SHORTER"
    case short = "STARTSCREEN_HABIT_SHORT"
    case lighter = "STARTSCREEN_HABIT_LIGHTER"
    case lighterWorkout = "STARTSCREEN_HABIT_LIGHTER_WORKOUT"
    case shortNight = "STARTSCREEN_HABIT_SHORT_NIGHT"
    case sleepOffer = "STARTSCREEN_HABIT_SLEEP_OFFER"
    case sleepSheet = "STARTSCREEN_HABIT_SLEEP_SHEET"
    case bar = "STARTSCREEN_HABIT_BAR"
    /// The workout that fills the week, then the page after it.
    case fillsWeek = "STARTSCREEN_HABIT_FILLS_WEEK"
    case week = "STARTSCREEN_HABIT_WEEK"
    case spare = "STARTSCREEN_HABIT_SPARE"
    case milestone = "STARTSCREEN_HABIT_MILESTONE"
    case filled = "STARTSCREEN_HABIT_FILLED"
    case ended = "STARTSCREEN_HABIT_ENDED"
    case habits = "STARTSCREEN_HABIT_WEEKS"
    case tubes = "STARTSCREEN_HABIT_TUBES"
}

struct HabitMomentScreen: View {
    let builder: CoreBuilder
    let router: AnyRouter
    let moment: HabitMoment

    @State private var isReady = false

    var body: some View {
        Group {
            if isReady { page } else { Color.canvas.ignoresSafeArea() }
        }
        .task {
            await prepare()
            isReady = true
        }
    }

    private func prepare() async {
        let interactor = builder.interactor
        switch moment {
        case .offer, .when, .queue, .cueWords, .who:
            break
        default:
            let habit = TrainingHabit(
                days: Array(TrainingHabit.daysInWeek), cue: TrainingHabit.Cue.afterWork.words, minutes: TrainingHabit.Cue.afterWork.minutes,
                identity: TrainingHabit.trainsWeekly(7)
            )
            try? await interactor.setTrainingHabit(habit)
        }
        if moment == .shortNight { interactor.answerAboutSleep(.yes(day: .distantPast)) }
        if moment == .sleepOffer { interactor.answerAboutSleep(.asked(day: Date())) }
        if [.lighter, .lighterWorkout, .sleepOffer].contains(moment), let run = interactor.activeMesocycleRun,
           let next = MesocycleSchedule.progress(of: run, sessions: interactor.workoutSessions).next {
            interactor.askForLighter(LighterAsk(
                day: Date(), mesocycleId: run.mesocycle.id, round: next.cycleIndex + 1, templateId: next.dayPlan.id
            ))
        } else {
            interactor.askForLighter(nil)
        }
        if moment == .late || moment == .wrongTime {
            interactor.reminderStore?.trainingMemory = .init(changedOn: Date().addingTimeInterval(-3 * 86_400))
        }
    }

    @ViewBuilder private var page: some View {
        switch moment {
        case .offer: setUp(.offer)
        case .when: setUp(.when)
        case .queue: setUp(.queue)
        case .cueWords: setUp(.cueWords)
        case .who: setUp(.who)
        case .wrongTime: setUp(.wrongTime)
        case .today, .late, .lighter, .shortNight, .sleepOffer: builder.todayView(router: router, delegate: TodayDelegate(opensOn: { $0 == .workout }))
        case .lighterWorkout: lighterWorkout
        case .shorter: HabitShorterMoment(builder: builder, router: router)
        case .sleepSheet: HabitSleepMoment(builder: builder, router: router)
        case .habits: workouts
        case .tubes: tubes
        case .filled: note(.filled(run: 8, spares: 1, nextSpareAt: 12))
        case .ended: note(.ended(run: 11))
        default: afterWorkout
        }
    }

    private func setUp(_ page: HabitSetUpPage) -> some View {
        builder.habitSetUpView(router: router, delegate: HabitSetUpDelegate(page: page))
    }

    @ViewBuilder private var lighterWorkout: some View {
        let interactor = builder.interactor
        let delegate = WorkoutTemplateDetailDelegate(
            nextIn: interactor.activeMesocycleRun, sessions: interactor.workoutSessions, light: interactor
        ) { }
        if let delegate { builder.workoutTemplateDetailView(router: router, delegate: delegate) }
    }

    private func note(_ ending: WeekNote.Ending) -> some View {
        builder.weekNoteView(router: router, delegate: WeekNoteDelegate(note: WeekNote(week: .now, ending: ending)))
    }

    @ViewBuilder private var afterWorkout: some View {
        let isShort = moment == .short
        if let after = AfterWorkout.sample(weeksBefore: isShort || moment == .bar ? 2 : 3, workouts: isShort || moment == .bar ? 2 : 3, isShort: isShort) {
            let steps = moment == .milestone ? 3 : moment == .spare ? 2 : moment == .week ? 1 : 0
            let presenter = AfterWorkoutPresenter(
                interactor: builder.interactor, router: CoreRouter(router: router, builder: builder), delegate: AfterWorkoutDelegate(after: after)
            )
            AfterWorkoutView(presenter: presenter)
                .onAppear { for _ in 0..<steps { presenter.onNextPressed() } }
        }
    }

    private var workouts: some View {
        let presenter = HabitsPresenter(interactor: builder.interactor, router: CoreRouter(router: router, builder: builder))
        return HabitsView(presenter: presenter, delegate: HabitsDelegate()).onAppear { presenter.onHabitPicked(.trained) }
    }

    private var tubes: some View {
        let counts = [3, 3, 1, 3, 4, 2, 3, 2]
        return PlanPage(title: "", subtitle: "") {
            WeekTubes(
                tubes: counts.enumerated().map { place, count in
                    WeekTubes.Tube(
                        id: Date(timeIntervalSince1970: Double(place) * 604_800), count: count, label: nil, isEnough: count >= 3, isAway: false,
                        isPicked: place == 7, shorts: place.isMultiple(of: 3) ? 1 : 0, filled: place == 5 ? 1 : 0, spoken: ""
                    )
                },
                enough: 3
            ) { _ in }
        }
    }
}

private struct HabitShorterMoment: View {
    let builder: CoreBuilder
    let router: AnyRouter

    var body: some View {
        Color.canvas.ignoresSafeArea().task {
            let presenter = TodaysWorkoutCardPresenter(interactor: builder.interactor, router: CoreRouter(router: router, builder: builder))
            await presenter.loadTargets()
            try? await Task.sleep(for: .milliseconds(700))
            presenter.onShorterPressed { }
        }
    }
}

private struct HabitSleepMoment: View {
    let builder: CoreBuilder
    let router: AnyRouter

    var body: some View {
        Color.canvas.ignoresSafeArea().task {
            try? await Task.sleep(for: .milliseconds(700))
            CoreRouter(router: router, builder: builder).showShortNightView(night: .mock) { }
        }
    }
}

#Preview("After a workout") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { HabitMomentScreen(builder: builder, router: $0, moment: .bar) }
}
