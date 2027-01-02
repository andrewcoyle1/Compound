//
//  TodayView.swift
//  Compound
//

import SwiftUI

struct TodayDelegate {
    /// The moment to open on, in place of what is next. For screenshots.
    var opensOn: ((TodayMoment.Kind) -> Bool)?

    var eventParameters: [String: Any]? {
        nil
    }
}

/// The user's own day: its moments along the top, the one that matters now filling the stage, then last
/// week, friends who trained and the week so far.
struct TodayView<WorkoutStage: View, WeekCard: View>: View {

    @State var presenter: TodayPresenter
    let delegate: TodayDelegate

    let profileTransitionId: String = "profile_button_transition"

    @ViewBuilder var workoutStage: (TodaysWorkoutCardDelegate) -> WorkoutStage
    @ViewBuilder var weekCard: (WorkoutStreakDelegate) -> WeekCard

    @Namespace private var namespace
    @Environment(\.isOpeningDone) private var isOpeningDone

    var body: some View {
        // Drawn again each minute: what is next, and what is late, depend on the time.
        TimelineView(.everyMinute) { _ in
            StageScreen { day } under: { underneath }
                // In here, so that it is the new day's after midnight.
                .navigationTitle(Text(verbatim: presenter.title))
        }
        .onChange(of: presenter.checklist.isComplete, initial: true) { _, isComplete in
            presenter.onChecklistCompletionChanged(isComplete: isComplete)
        }
        .task(id: isOpeningDone ? presenter.reachedTargets : []) { await presenter.celebrateTargets() }
        .toolbarTitleDisplayMode(.inlineLarge)
        .onAppear { presenter.onViewAppear(delegate: delegate, isOpeningDone: isOpeningDone) }
        .onChange(of: isOpeningDone) { presenter.onOpeningFinished() }
        .onDisappear { presenter.onViewDisappear(delegate: delegate) }
        .toolbar { toolbarContent }
    }

    // MARK: - The day

    @ViewBuilder
    private var day: some View {
        let moments = presenter.moments
        if let shown = presenter.shownMoment(of: moments, delegate: delegate) {
            let strip = TodayStrip(moments.all, shownId: shown.id)
            VStack(spacing: 0) {
                Ribbon(
                    stops: strip.moments.map(\.stop),
                    behind: moments.behind,
                    stacks: strip.stacks.map(\.ribbonStack),
                    selection: Binding(
                        get: { shown.id },
                        set: { presenter.onMomentPicked($0, from: shown, in: moments) }
                    )
                )
                .padding(.horizontal, Spacing.m)
                .padding(.top, Spacing.m)
                MomentStage(presenter: presenter, moment: shown, workoutStage: workoutStage)
                    // It comes in from the side its circle is on.
                    .entersStage(from: presenter.picked.map { $0.isLater ? StageMetrics.travel : -StageMetrics.travel } ?? 0)
                    .id(shown.id)
            }
        }
    }

    // MARK: - Under the stage

    @ViewBuilder
    private var shortDay: some View {
        if let done = presenter.shortDayDone {
            ShortDayDonePlate(
                title: done.title, detail: done.detail, isBusy: presenter.isAnsweringShortDay,
                onUndo: done.canUndo ? { Task { await presenter.onShortDayUndoPressed(done) } } : nil
            )
        } else if let reading = presenter.shortDay {
            ShortDayPlate(
                reading: reading, isBusy: presenter.isAnsweringShortDay,
                onEverything: { Task { await presenter.onShortDayEverythingPressed(reading) } },
                onMissed: { presenter.onShortDayMissedPressed(reading) }
            )
            .onAppear { presenter.onShortDayShown(reading) }
            .settles(0)
        }
    }

    /// The week of the training plan, and a new plan when there is a reason for one.
    @ViewBuilder
    private var racePlan: some View {
        if let today = presenter.racePlanToday {
            if today.hasProposal {
                TodayLinkPlate(
                    title: String(localized: "A plan that fits better?"),
                    detail: String(localized: "See what would change")
                ) {
                    presenter.onRacePlanProposalPressed()
                } leading: {
                    TodayLinkSymbol(symbol: Symbol.racePlan)
                }
                .settles(0)
            }
            TodayPlanWeekPlate(content: today) { presenter.onRacePlanWeekPressed(today) }
                .settles(0)
            if let note = today.liftNote, presenter.hasActiveMesocycle {
                ProgressNote(
                    symbol: note.isLight ? Symbol.lighter : Symbol.workout, title: note.title, detail: note.detail,
                    method: note.isLight ? .lighterDay : nil
                )
                    .settles(1)
            }
        }
    }

    /// Right under the workout that was made lighter, which is why it is asked.
    @ViewBuilder
    private var sleep: some View {
        if presenter.offersSleep {
            SleepOfferPlate(
                isBusy: presenter.isAskingForSleep,
                onRead: { Task { await presenter.onReadSleepPressed() } },
                onNo: { presenter.onNoSleepPressed() }
            )
            .settles(0)
        } else if presenter.saysSleepIsOn {
            ProgressNote(
                symbol: Symbol.sleep, title: String(localized: "Short nights will show here"),
                detail: String(localized: "Nothing shows after a normal one.")
            )
            .settles(0)
        }
    }

    @ViewBuilder
    private var underneath: some View {
        if presenter.isOffline {
            OfflineNote(text: String(localized: "Offline, and everything still works. What you log is saved on this iPhone and sent when you're back."))
                .padding(.horizontal, PlateMetrics.padding)
                .settles(0)
        }
        if let part = presenter.goalPart {
            GoalPartPlate(part: part, detail: presenter.goalPartDetail) { presenter.onGoalPartClosed(part) }
                .task(id: part) { await presenter.onGoalPartShown(part) }
                .settles(0)
        }
        sleep
        racePlan
        shortDay
        if presenter.showsFoodOff {
            TodayLinkPlate(title: String(localized: "Food is off"), detail: String(localized: "Turn it on in Settings any day")) {
                presenter.onFoodOffPressed()
            } leading: {
                TodayLinkSymbol(symbol: Symbol.meal)
            }
            .contextMenu {
                Button("Hide", systemImage: Symbol.close) { presenter.onFoodOffHidden() }
            }
            .accessibilityAction(named: Text("Hide")) { presenter.onFoodOffHidden() }
            .settles(0)
        }
        if presenter.offersAccount {
            TodayLinkPlate(
                title: String(localized: "No account yet"),
                detail: String(localized: "Without one, you can't get this back on another device")
            ) {
                presenter.onAccountOfferPressed()
            } leading: {
                TodayLinkSymbol(symbol: Symbol.profile)
            }
            .contextMenu {
                Button("Hide", systemImage: Symbol.close) { presenter.onAccountOfferDismissed() }
            }
            .accessibilityAction(named: Text("Hide")) { presenter.onAccountOfferDismissed() }
            .settles(0)
        }
        if let question = presenter.wrongTimeQuestion {
            TodayLinkPlate(title: question, detail: String(localized: "Change the moment, or the days")) {
                presenter.onWrongTimePressed()
            } leading: {
                TodayLinkSymbol(symbol: Symbol.duration)
            }
            .settles(0)
        }
        if presenter.showsWeeklyReviewCard {
            TodayLinkPlate(title: String(localized: "Last Week"), detail: presenter.lastWeekText) {
                presenter.onWeeklyReviewPressed()
            } leading: {
                TodayLinkSymbol(symbol: Symbol.week)
            }
            .settles(0)
        }
        if let pulse = presenter.socialPulseText {
            TodayLinkPlate(title: pulse, detail: String(localized: "Say well done")) {
                presenter.onSocialPulsePressed()
            } leading: {
                TodayFaces(friends: presenter.friendsTrainedToday)
            }
            .settles(1)
        }
        if presenter.isNew, presenter.followsNobody {
            TodayLinkPlate(title: String(localized: "Find people you know"), detail: String(localized: "See when they train")) {
                presenter.onSocialPulsePressed()
            } leading: {
                TodayLinkSymbol(symbol: Symbol.friends)
            }
            .settles(1)
        }
        if presenter.showsStarter, !presenter.starter.done.contains(.strava) {
            stravaPlate.settles(2)
        }
        if let news = presenter.whatsNews {
            WhatsNewPlate(summary: news.summary) { presenter.onWhatsNewPressed(news) } onClose: { presenter.onWhatsNewClosed() }
                .onAppear { presenter.onWhatsNewShown() }
                .settles(2)
        }
        if let comeback = presenter.comeback {
            ComebackPlate(comeback: comeback, bestStreak: presenter.bestStreak).settles(3)
        } else if !presenter.isNew {
            weekCard(WorkoutStreakDelegate()).settles(3)
        }
    }

    private var stravaPlate: some View {
        TodayLinkPlate(title: TodayStarter.Step.strava.title, detail: String(localized: "Send the workouts you finish")) {
            presenter.onStarterStepPressed(.strava)
        } leading: {
            TodayLinkSymbol(symbol: Symbol.cardio)
        }
        .contextMenu {
            Button("Hide", systemImage: Symbol.close) { presenter.onStarterDismissed() }
        }
        .accessibilityAction(named: Text("Hide")) { presenter.onStarterDismissed() }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        #if DEV || MOCK
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                presenter.onDevSettingsPressed()
            } label: {
                Image(systemName: "info")
            }
            .accessibilityLabel("Developer settings")
        }
        ToolbarSpacer(.fixed, placement: .topBarTrailing)
        #endif

        AskCoachToolbarItem { presenter.onAskCoachPressed() }
        ToolbarSpacer(.fixed, placement: .topBarTrailing)

        // The same quick actions the other tabs keep behind their add button.
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                if !presenter.isTrainingOnly {
                    Button("Log Meal", systemImage: Symbol.meal) {
                        presenter.onLogMealPressed()
                    }
                    Button("Log Weight", systemImage: Symbol.scaleWeight) {
                        presenter.onLogWeightPressed()
                    }
                }
                Button("Start Empty Workout", systemImage: Symbol.workout) {
                    presenter.onStartEmptyWorkoutPressed()
                }
            } label: {
                Image(systemName: Symbol.add)
            }
            .accessibilityLabel("Log")
        }
        ToolbarSpacer(.fixed, placement: .topBarTrailing)

        ToolbarItem(placement: .topBarTrailing) {
            ProfileButton(
                action: {
                    presenter.onProfilePressed(transitionId: profileTransitionId, namespace: namespace)
                },
                imageUrl: presenter.userImageUrl
            )
            .matchedTransitionSource(id: profileTransitionId, in: namespace)
        }
    }
}

extension CoreBuilder {

    func todayView(router: AnyRouter, delegate: TodayDelegate) -> some View {
        TodayView(
            presenter: TodayPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            delegate: delegate,
            workoutStage: { stageDelegate in
                self.todaysWorkoutStage(router: router, delegate: stageDelegate)
            },
            weekCard: { streakDelegate in
                self.workoutStreakCardView(router: router, delegate: streakDelegate)
            }
        )
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    RouterView { router in
        builder.todayView(router: router, delegate: TodayDelegate())
    }
}
