//
//  HabitSetUpView.swift
//  Compound
//

import SwiftUI

/// The days, the moment and who someone is becoming: one page of it. The pages share a presenter.
struct HabitSetUpView: View {
    @State var presenter: HabitSetUpPresenter
    let page: HabitSetUpPage

    var body: some View {
        Group {
            switch page {
            case .offer: HabitOfferPage(presenter: presenter)
            case .when: HabitWhenPage(presenter: presenter)
            case .queue: HabitQueuePage(presenter: presenter)
            case .cueWords: HabitCueWordsPage(presenter: presenter)
            case .who: HabitWhoPage(presenter: presenter)
            case .identityWords: HabitIdentityWordsPage(presenter: presenter)
            case .wrongTime: HabitWrongTimePage(presenter: presenter)
            }
        }
        .navigationBarBackButtonHidden(page == .offer)
        .toolbar {
            if page == presenter.page {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { presenter.onNotNowPressed() }
                }
            }
        }
        .onAppear { presenter.onViewAppear(page) }
    }
}

// MARK: - The offer

private struct HabitOfferPage: View {
    let presenter: HabitSetUpPresenter

    var body: some View {
        PlanPage(title: "", subtitle: "") {
            MilestonePlate(milestone: Milestone(kind: .workouts, count: presenter.workoutCount, isEarned: true), size: 176)
                .settles()
                .frame(maxWidth: .infinity)
                .padding(.vertical, Spacing.l)
            StageTitle(title: presenter.offerTitle)
            VStack(alignment: .leading, spacing: Spacing.s) {
                Text("Want the next one to be easier to start?").plateFont(.title)
                Text("Pick your days and a moment that already happens, like getting home from work. The app reminds you in those words.")
                    .plateFont(.body)
                    .foregroundStyle(.inkSecondary)
            }
            .padding(Spacing.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .plateSurface()
            ProgressNote(
                symbol: Symbol.duration, title: String(localized: "Takes a few seconds"),
                detail: String(localized: "Change it or turn it off at any time."), method: .trainingHabit
            )
        }
        .footActions {
            Button("Pick My Days", systemImage: Symbol.calendar) { presenter.onPickDaysPressed() }.buttonStyle(.platePrimaryWide)
            Button("Not Now") { presenter.onNotNowPressed() }.buttonStyle(.plateQuietWide)
        }
    }
}

// MARK: - The days and the moment

private struct HabitWhenPage: View {
    @Bindable var presenter: HabitSetUpPresenter
    /// Scales with the line between its two, which is otherwise the bigger one at large text.
    @ScaledMetric(relativeTo: .title2) private var sentence: CGFloat = 34

    var body: some View {
        PlanPage(title: "", subtitle: "") {
            VStack(alignment: .leading, spacing: 0) {
                Text("\(presenter.cue),").posterFont(size: sentence)
                Text("\(presenter.daysText),").plateFont(.title).foregroundStyle(.inkSecondary)
                Text("I train.").posterFont(size: sentence)
            }
            .contentTransition(.opacity)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            HStack(spacing: Spacing.xs) {
                ForEach(presenter.weekdays, id: \.self) { day in
                    Button { presenter.onDayPressed(day) } label: {
                        Text(verbatim: presenter.letter(day))
                            .plateFont(.figureSmall)
                            .frame(maxWidth: .infinity, minHeight: PlateMetrics.actionWide)
                            .plateSurface(presenter.days.contains(day) ? .picked : .surface, radius: PlateMetrics.keyRadius)
                    }
                    .buttonStyle(.platePress)
                    .accessibilityLabel(Text(verbatim: presenter.name(day)))
                    .accessibilityAddTraits(presenter.days.contains(day) ? .isSelected : [])
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            PlateGrid {
                ForEach(TrainingHabit.Cue.allCases, id: \.self) { cue in
                    ChoicePlate(
                        title: cue.words, detail: TrainingHabit.timeText(cue.minutes), isPicked: presenter.isPicked(cue)
                    ) { presenter.onCuePressed(cue) }
                }
            }
            if presenter.isOwnCue {
                ChoiceRow(title: presenter.cue, detail: presenter.timeText, symbol: Symbol.edit, isPicked: true) { presenter.onOwnCuePressed() }
            } else {
                HabitOwnWordsButton { presenter.onOwnCuePressed() }
            }
            Button { presenter.onQueuePressed() } label: {
                ProgressNote(
                    symbol: Symbol.calendar, title: String(localized: "The day says when, your plan says what"),
                    detail: String(localized: "Miss one and the next day picks it up.")
                )
            }
            .buttonStyle(.platePress)
            .accessibilityHint("Shows how a missed day works")
            if presenter.isEditing {
                HabitReminderSwitch(presenter: presenter)
                Button("Stop These Days", role: .destructive) { Task { await presenter.onStopPressed() } }
                    .buttonStyle(PlateCanvasStyle())
            }
        }
        .footCard {
            FootFigure(figure: presenter.days.count.formatted(), detail: presenter.days.count == 1 ? String(localized: "workout a week") : String(localized: "workouts a week")) {
                Button(presenter.isEditing ? "Save" : "Next", systemImage: presenter.isEditing ? Symbol.selected : Symbol.nextField) {
                    Task { await presenter.onWhenDone() }
                }
                .buttonStyle(.platePrimary)
                .disabled(presenter.isSaving)
            }
        }
    }
}

/// Dashed, because there are no words of their own yet.
private struct HabitOwnWordsButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("In My Own Words", systemImage: Symbol.edit)
                .plateFont(.action)
                .foregroundStyle(.inkSecondary)
                .frame(maxWidth: .infinity, minHeight: PlateMetrics.actionWide)
                .plateSurface(.missing)
        }
        .buttonStyle(.platePress)
    }
}

private struct HabitReminderSwitch: View {
    @Bindable var presenter: HabitSetUpPresenter

    var body: some View {
        Toggle(isOn: $presenter.reminds) {
            HStack(spacing: Spacing.m) {
                Image(systemName: Symbol.notifications).plateFont(.plateTitle).symbolColumn().accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text("Remind Me").plateFont(.plateTitle)
                    Text("\(presenter.timeText), on those days").plateFont(.detail).foregroundStyle(.inkSecondary)
                }
            }
        }
        .padding(Spacing.l)
        .plateSurface()
    }
}

// MARK: - How the days and the plan fit

private struct HabitQueuePage: View {
    let presenter: HabitSetUpPresenter
    /// Kept or missed, for six days of an example.
    @State private var kept = [true, false, true, true, true, true]

    private var names: [String] { [String(localized: "Leg Day"), String(localized: "Push Day"), String(localized: "Pull Day")] }

    var body: some View {
        PlanPage(title: "", subtitle: "") {
            StageTitle(title: String(localized: "Your days say when. Your plan says what."))
            week(String(localized: "This week"), from: 0)
            week(String(localized: "Next week"), from: 3)
            ProgressNote(symbol: Symbol.calendar, title: message.title, detail: message.detail)
        }
        .footAction(String(localized: "Got It"), symbol: Symbol.selected) { presenter.onQueueDone() }
    }

    private func week(_ title: String, from first: Int) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text(verbatim: title).plateFont(.detailStrong).foregroundStyle(.inkSecondary)
            HStack(spacing: Spacing.s) {
                ForEach(first..<first + 3, id: \.self) { place in day(place) }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func day(_ place: Int) -> some View {
        let isKept = kept[place]
        // A missed day takes nothing off the plan, so the next day has the same workout.
        let workout = names[kept.prefix(place).count { $0 } % names.count]
        return Button { kept[place].toggle() } label: {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(verbatim: TrainingHabit(days: [1 + place % 3 * 2], cue: "", minutes: 0).dayNames())
                    .plateFont(.noteStrong)
                    .foregroundStyle(.inkSecondary)
                Text(verbatim: isKept ? workout : String(localized: "Nothing")).plateFont(.plateTitle)
                if !isKept {
                    Text("\(workout) waits").plateFont(.note).foregroundStyle(.inkSecondary)
                }
            }
            .multilineTextAlignment(.leading)
            .padding(PlateMetrics.padding)
            .frame(maxWidth: .infinity, minHeight: PlateMetrics.height, maxHeight: .infinity, alignment: .topLeading)
            .plateSurface(isKept ? .surface : .missing)
        }
        .buttonStyle(.platePress)
        .accessibilityHint(isKept ? Text("Misses this day") : Text("Keeps this day"))
    }

    private var message: (title: String, detail: String) {
        let missed = kept.count { !$0 }
        guard missed > 0 else { return (String(localized: "Every day kept"), String(localized: "Tap a day to miss it.")) }
        return (String(localized: "\(missed) days missed, nothing lost"), String(localized: "The next day picks up where you left off."))
    }
}

// MARK: - Who

private struct HabitWhoPage: View {
    let presenter: HabitSetUpPresenter

    var body: some View {
        PlanPage(title: "", subtitle: "") {
            StageTitle(title: String(localized: "I'm becoming someone…"))
            Text("Only you see this. The app says it back when it's true.").plateFont(.body).foregroundStyle(.inkSecondary)
            ForEach(HabitSetUpPresenter.Identity.allCases, id: \.self) { identity in
                let words = presenter.words(identity)
                ChoiceRow(
                    title: words.prefix(1).uppercased() + words.dropFirst(), detail: presenter.detail(identity),
                    symbol: symbol(identity), isPicked: presenter.identity == identity
                ) { presenter.onIdentityPressed(identity) }
            }
            if let own = presenter.pickedOwnIdentity {
                ChoiceRow(title: own.prefix(1).uppercased() + own.dropFirst(), symbol: Symbol.edit, isPicked: true) {
                    presenter.onOwnIdentityPressed()
                }
            } else {
                HabitOwnWordsButton { presenter.onOwnIdentityPressed() }
            }
            if !presenter.isEditing { HabitReminderSwitch(presenter: presenter) }
        }
        .footAction(
            presenter.isEditing ? String(localized: "Save") : String(localized: "That's My Plan"),
            symbol: Symbol.selected, isEnabled: !presenter.isSaving
        ) { Task { await presenter.save() } }
    }

    private func symbol(_ identity: HabitSetUpPresenter.Identity) -> String {
        switch identity {
        case .trainsWeekly: Symbol.calendar
        case .stronger: Symbol.goHigher
        case .kids: Symbol.cardio
        }
    }
}

// MARK: - Their own words

private struct HabitCueWordsPage: View {
    @Bindable var presenter: HabitSetUpPresenter
    @FocusState private var isTyping: Bool

    var body: some View {
        PlanPage(title: "", subtitle: "") {
            StageTitle(title: String(localized: "When does it happen?"))
            HabitWordsField(prompt: String(localized: "After I drop the kids off"), text: $presenter.draft).focused($isTyping)
            DatePicker(selection: $presenter.draftTime, displayedComponents: .hourAndMinute) {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text("Around").plateFont(.plateTitle)
                    Text("so the reminder comes at the right time").plateFont(.detail).foregroundStyle(.inkSecondary)
                }
            }
            .padding(Spacing.l)
            .plateSurface()
            if !presenter.trimmedDraft.isEmpty {
                ProgressNote(
                    symbol: Symbol.notifications, title: String(localized: "\(presenter.trimmedDraft), I train"),
                    detail: String(localized: "How it will read")
                )
            }
        }
        .footAction(String(localized: "Use These Words"), symbol: Symbol.selected, isEnabled: !presenter.trimmedDraft.isEmpty) {
            presenter.onCueWordsDone()
        }
        .onAppear { isTyping = true }
    }
}

private struct HabitIdentityWordsPage: View {
    @Bindable var presenter: HabitSetUpPresenter
    @FocusState private var isTyping: Bool

    var body: some View {
        PlanPage(title: "", subtitle: "") {
            StageTitle(title: String(localized: "I'm becoming someone…"))
            HabitWordsField(prompt: String(localized: "who keeps going"), text: $presenter.draft).focused($isTyping)
            Text("Only you see this. The app says it back when it's true.").plateFont(.body).foregroundStyle(.inkSecondary)
        }
        .footAction(String(localized: "Use These Words"), symbol: Symbol.selected, isEnabled: !presenter.trimmedDraft.isEmpty) {
            presenter.onIdentityWordsDone()
        }
        .onAppear { isTyping = true }
    }
}

private struct HabitWordsField: View {
    let prompt: String
    @Binding var text: String

    var body: some View {
        TextField(prompt, text: $text, axis: .vertical)
            .plateFont(.title)
            .lineLimit(1...3)
            .padding(Spacing.l)
            .plateSurface(isRinged: true)
    }
}

// MARK: - Two in a row

private struct HabitWrongTimePage: View {
    let presenter: HabitSetUpPresenter

    var body: some View {
        PlanPage(title: "", subtitle: "") {
            StageTitle(title: String(localized: "Is \(presenter.habit.cueInside) still a good time?"))
            Text("The last few got away, so maybe the time is wrong, not you.").plateFont(.body).foregroundStyle(.inkSecondary)
            ForEach(presenter.otherCues, id: \.self) { cue in
                row(.cue(cue), title: cue.words, detail: presenter.detail(ofOther: cue), symbol: cue.symbol)
            }
            row(.keep, title: String(localized: "\(presenter.cue) is fine"), detail: String(localized: "keep it as it is"), symbol: Symbol.selected)
            if presenter.offersFewerDays {
                row(
                    .fewerDays, title: String(localized: "Fewer days"),
                    detail: String(localized: "\(presenter.days.count - 1) a week is a real week too"), symbol: Symbol.calendar
                )
            }
        }
        .footAction(action, symbol: Symbol.selected, isEnabled: !presenter.isSaving) { Task { await presenter.onWrongTimeDone() } }
    }

    private var action: String {
        switch presenter.choice {
        case .cue: String(localized: "Change It")
        case .keep: String(localized: "Keep It")
        case .fewerDays: String(localized: "Pick My Days")
        }
    }

    private func row(_ choice: HabitSetUpPresenter.WrongTimeChoice, title: String, detail: String, symbol: String) -> some View {
        ChoiceRow(title: title, detail: detail, symbol: symbol, isPicked: presenter.choice == choice) { presenter.onChoicePressed(choice) }
    }
}

// MARK: - Ways in

extension CoreBuilder {
    func habitSetUpView(router: AnyRouter, delegate: HabitSetUpDelegate) -> some View {
        HabitSetUpView(
            presenter: HabitSetUpPresenter(interactor: interactor, router: CoreRouter(router: router, builder: self), delegate: delegate),
            page: delegate.page
        )
    }
}

extension CoreRouter {
    /// Over the screen it was asked for on. Done closes all of it.
    func showHabitSetUpView(delegate: HabitSetUpDelegate) {
        router.showScreen(.sheet) { router in
            builder.habitSetUpView(router: router, delegate: delegate)
        }
    }

    /// Next on the tracker's own cover, after a workout.
    func pushHabitOffer() {
        router.showScreen(.push) { router in
            builder.habitSetUpView(router: router, delegate: HabitSetUpDelegate(page: .offer))
        }
    }

    /// On top of whichever page is showing. They share the first page's router, which would put the third under the second.
    func showHabitSetUpPage(_ page: HabitSetUpPage, presenter: HabitSetUpPresenter) {
        router.showScreen(.push, location: .append) { _ in HabitSetUpView(presenter: presenter, page: page) }
    }
}

#Preview("The offer") { HabitSetUpPreview(page: .offer) }
#Preview("When") { HabitSetUpPreview(page: .when) }
#Preview("The plan's order") { HabitSetUpPreview(page: .queue) }
#Preview("Who") { HabitSetUpPreview(page: .who) }
#Preview("Own words") { HabitSetUpPreview(page: .cueWords) }
#Preview("Two in a row") { HabitSetUpPreview(page: .wrongTime) }

private struct HabitSetUpPreview: View {
    let page: HabitSetUpPage

    var body: some View {
        let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
        RouterView { builder.habitSetUpView(router: $0, delegate: HabitSetUpDelegate(page: page)) }
    }
}
