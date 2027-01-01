//
//  MonthOfUseTests.swift
//  CompoundUnitTests
//
//  Seven weeks of one made-up person, day by day, through the app's own managers and screens, on a clock
//  the test moves. How to run it is in docs/specs/swiftui/building.md, "A month of use". It writes a diary
//  of what each day showed to MONTH_DIARY.
//

import Foundation
import SwiftUI
import Testing
@testable import Compound

@MainActor
@Suite(.serialized, .enabled(if: FakeClock.isLoaded))
struct MonthOfUseTests {

    /// What a day looks like to the person, as text, so that two ways of getting there can be compared.
    struct Look: Equatable {
        var title = ""
        var ribbon: [String] = []
        var opensOn = ""
        var nextWorkout = ""
        var eatToday = ""
        var checkInWeek = ""
        var lastWeek = ""
        var streak = ""
        var block = ""
        var notes: [String] = []

        var text: String {
            [
                title, "opens \(opensOn)", "[\(ribbon.joined(separator: " "))]", "next \(nextWorkout)", "eat \(eatToday)",
                checkInWeek.isEmpty ? "" : "CHECK-IN \(checkInWeek)", lastWeek.isEmpty ? "" : "LAST WEEK \(lastWeek)", streak, block
            ].filter { !$0.isEmpty }.joined(separator: " | ") + notes.map { " | \($0)" }.joined()
        }
    }

    private struct Meal {
        let name: String
        let hour: Int
        let share: Double

        static let all = [
            Meal(name: "Porridge", hour: 8, share: 0.25), Meal(name: "Chicken and rice", hour: 13, share: 0.35),
            Meal(name: "Salmon and potatoes", hour: 20, share: 0.4)
        ]
    }

    private static let dublin = TimeZone(identifier: "Europe/Dublin") ?? .gmt
    private static let newYork = TimeZone(identifier: "America/New_York") ?? .gmt

    // Thursday, March 4, 2027. The clocks go forward in Dublin on Sunday the 28th, day 24.
    private static let days = 0..<47
    private static let noFood: Set<Int> = [5, 9, 10, 20]
    private static let noWeighIn: Set<Int> = [3, 6, 9, 10, 13, 18, 19, 23, 27, 31]
    private static let noTraining: Set<Int> = [2, 6, 9, 10, 17, 24]
    private static let inNewYork = 16...22
    private static let offline = 11...14
    private static let newPhoneOn = 26
    /// Trains past midnight.
    private static let trainsLate = 22
    /// Leaves Monday's check-in to Wednesday.
    private static let putsOffCheckIn = 32...33
    /// Starts the plan again once it is done.
    private static let nextPlanOn = 34

    private func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar.date(from: DateComponents(year: 2027, month: 3, day: 4 + day, hour: hour, minute: minute)) ?? .distantPast
    }

    private func move(to date: Date) { FakeClock.set(date) }

    /// The same each time, and up and down by about `size`.
    private func wobble(_ seed: Int, _ size: Double) -> Double {
        (sin(Double(seed) * 12.9898) * 43_758.5453).truncatingRemainder(dividingBy: 1) * size
    }

    @Test("Seven weeks with missed days, a clock change, a trip, days offline and a new phone", .timeLimit(.minutes(10)))
    func aMonth() async throws {
        let before = NSTimeZone.default
        defer {
            NSTimeZone.default = before
            FakeClock.set(Date(timeIntervalSince1970: 1_798_800_000))
        }
        NSTimeZone.default = Self.dublin
        move(to: at(0, 9))
        let cloud = Cloud()
        var phone = try await signedUp(on: cloud)
        var diary: [String] = []
        var kilograms = 84.0
        var checkedIn: [String] = []
        var offers = 0

        for day in Self.days {
            NSTimeZone.default = Self.inNewYork.contains(day) ? Self.newYork : Self.dublin
            move(to: at(day, 7, 15))
            phone.cloud.isOnline = !Self.offline.contains(day)
            if day == Self.newPhoneOn {
                let old = look(at: await phone.openedAfresh(), of: phone)
                // Only a signed-in person can move to another phone.
                try cloud.set(UserModel.CodingKeys.isAnonymous.rawValue, to: false, in: "users")
                phone = try await Phone(cloud)
                #expect(look(at: phone.today, of: phone) == old, "A new phone shows another day")
            }

            // Left open since last night, and opened afresh, show the same day.
            let leftOpen = look(at: phone.today, of: phone)
            let morning = look(at: await phone.openedAfresh(), of: phone)
            #expect(leftOpen == morning, "Day \(day): left open overnight, Today is not the day's")
            diary.append(stamp() + morning.text)
            #expect(phone.today.sessionFinishedToday == nil, "Day \(day): last night's workout counts for today")
            #expect(!morning.lastWeek.hasPrefix("0 of") || morning.notes.contains("ate last week"), "Day \(day): \(morning.lastWeek)")

            if !Self.noWeighIn.contains(day) { try await phone.weighIn(((kilograms + wobble(day, 0.5)) * 10).rounded() / 10) }
            if !morning.checkInWeek.isEmpty, !Self.putsOffCheckIn.contains(day) {
                #expect(!checkedIn.contains(morning.checkInWeek), "Day \(day): asked about \(morning.checkInWeek) twice")
                checkedIn.append(morning.checkInWeek)
                diary.append(stamp() + (try await checkIn(on: phone)))
            }
            if phone.today.offersAccount {
                diary.append(hideAccountOffer(on: phone, day))
                offers += 1
            }
            if day == Self.nextPlanOn { try await startPlan(on: phone) }
            phone.today.onViewAppear(delegate: TodayDelegate())
            await phone.settle()

            let eaten = try await aDay(day, on: phone, diary: &diary)
            // Burns 2,650 a day, whatever the formula says.
            kilograms += (eaten - 2_650) / 7_700
        }
        diary += progress(on: phone)
        diary.append("weighs \(kilograms)")
        #expect(offers == 2, "Offered an account \(offers) times")
        #expect(phone.cloud.unreadable.isEmpty, "\(phone.cloud.unreadable)")
        write(diary)
    }

    /// Meals, the workout if it is wanted, and the evening. Answers what was eaten.
    private func aDay(_ day: Int, on phone: Phone, diary: inout [String]) async throws -> Double {
        let target = phone.interactor.currentDietPlan?.day(on: Date())?.calories ?? 2_500
        let total = target + wobble(day + 100, 220)
        let ate = !Self.noFood.contains(day)
        for meal in Meal.all {
            if meal.hour == 20, day != Self.trainsLate { try await train(day, at: at(day, 18), on: phone, diary: &diary) }
            move(to: at(day, meal.hour))
            if ate { try await phone.eat(meal.name, kcal: total * meal.share, protein: 160 * meal.share) }
        }
        move(to: at(day, 21, 30))
        await phone.settle()
        diary.append(stamp() + look(at: await phone.openedAfresh(), of: phone).text)
        if day == Self.trainsLate { try await train(day, at: at(day, 23, 30), on: phone, diary: &diary) }
        return ate ? total : 2_500
    }

    private func train(_ day: Int, at start: Date, on phone: Phone, diary: inout [String]) async throws {
        guard !Self.noTraining.contains(day) else { return }
        move(to: start)
        guard let done = try await phone.train(setClock: move) else { return }
        let lifts = done.exercises.map { exercise in
            "\(exercise.name) " + exercise.sets.map { "\($0.weightKg ?? 0)x\($0.reps ?? 0)" }.joined(separator: ",")
        }
        diary.append(stamp() + "trained \(done.name): \(lifts.joined(separator: "; "))")
    }

    private func startPlan(on phone: Phone) async throws {
        let program = try #require(phone.interactor.prebuiltMesocycles.first { $0.id == "program-531" })
        try await phone.interactor.startPrebuiltMesocycle(program)
        await phone.settle()
        #expect(phone.interactor.activeMesocycleRun != nil, "No program to train")
    }

    private func signedUp(on cloud: Cloud) async throws -> Phone {
        let userId = UserAuthInfo.mock(isAnonymous: false).uid
        try cloud.seed(UserModel(
            userId: userId, isAnonymous: true, creationDate: Date(),
            submittedDateOfBirth: Calendar.current.date(byAdding: .year, value: -32, to: Date()), submittedGender: .male,
            submittedHeightCentimeters: 180, submittedWeightKilograms: 84, submittedExerciseFrequency: .threeToFour,
            submittedDailyActivityLevel: .moderate, submittedWeightUnitPreference: .kilograms, didCompleteOnboarding: true,
            acceptedHealthDisclaimerVersion: UserModel.currentHealthDisclaimerVersion, acceptedHealthDisclaimerDate: Date()
        ), in: "users")
        let phone = try await Phone(cloud)
        #expect(phone.interactor.userId == userId)
        let goal = WeightGoal(
            userId: userId, objective: .loseWeight, startingWeightKg: 84, targetWeightKg: 83, weeklyChangeKg: 0.5, id: UUID().uuidString
        )
        try await phone.interactor.saveGoal(goal)
        try await phone.interactor.updateCurrentGoalId(goalId: goal.id)
        await phone.settle()
        let plan = phone.interactor.computeDietPlan(user: phone.interactor.currentUser, delegate: DietPlanDelegate(
            preferredDiet: .balanced, calorieFloor: .standard, calorieDistribution: .even, proteinIntake: .moderate, isFromSettings: false
        ))
        try await phone.interactor.saveDietPlan(plan)
        try await startPlan(on: phone)
        // The app first shows Today once all of this is there.
        phone.today.onViewAppear(delegate: TodayDelegate())
        await phone.settle()
        return phone
    }

    // MARK: - Reading the screens

    /// A few minutes after the day's two looks: hidden between them, the offer's seven days would end between them too.
    private func hideAccountOffer(on phone: Phone, _ day: Int) -> String {
        move(to: at(day, 7, 20))
        phone.today.onAccountOfferDismissed()
        return stamp() + "hides the account offer"
    }

    private func look(at today: TodayPresenter, of phone: Phone) -> Look {
        let moments = today.moments
        let streak = phone.interactor.weeklyStreak
        var look = Look()
        look.title = today.title
        look.ribbon = moments.all.map { moment in
            let time = moment.time.map { $0.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute().locale(Locale(identifier: "en_GB"))) } ?? ""
            return "\(moment.eventName)\(moment.isDone ? "+" : "")\(time.isEmpty ? "" : "@\(time)")"
        }
        look.opensOn = today.shownMoment(of: moments, delegate: TodayDelegate())?.eventName ?? "nothing"
        look.nextWorkout = today.todaysWorkoutTemplate?.name ?? "none"
        look.eatToday = today.nutritionTarget.map { "\(Int($0.calories))" } ?? "none"
        look.checkInWeek = today.dueCheckInWeekStart?.dayKey ?? ""
        look.lastWeek = today.showsWeeklyReviewCard ? today.lastWeekText : ""
        look.streak = "streak \(streak.weeks), \(streak.sessionsThisWeek)/\(streak.goal) \(streak.state)"
        if let ended = today.endedBlock { look.block = "BLOCK DONE \(ended.block.name), plan done \(ended.isPlanDone)" }
        if today.offersAccount { look.notes.append("offers account") }
        if today.greetsBack { look.notes.append("WELCOME BACK") }
        if phone.interactor.isCurrentGoalReached { look.notes.append("goal reached") }
        if phone.interactor.userMeals.contains(where: { Calendar.current.isDate($0.date, equalTo: today.lastWeek, toGranularity: .weekOfYear) }) {
            look.notes.append("ate last week")
        }
        return look
    }

    final class StoryRouter: WeekStoryRouter {
        let router: AnyRouter = TestRouting.anyRouter
        var alerts: [String] = []
        func showCoach(context: CoachContext) { }
        func showShareSheet(items: [Any]) { }
        func showAlert(error: Error) { alerts.append("\(error)") }
        func showAlert(title: String, subtitle: String?, buttons: (@Sendable () -> AnyView)?) { alerts.append(title) }
        func showSimpleAlert(title: String, subtitle: String?) { alerts.append(title) }
    }

    /// Goes through the check-in, takes a new target when there is one, and answers what it said.
    private func checkIn(on phone: Phone) async throws -> String {
        let today = await phone.openedAfresh()
        guard let week = today.dueCheckInWeekStart else { return "the check-in was gone" }
        let router = StoryRouter()
        let story = WeekStoryPresenter(interactor: phone.interactor, router: router)
        story.onViewAppear(delegate: WeekStoryDelegate(week: .checkIn(weekStart: week)))
        let estimate = phone.interactor.currentExpenditure
        let fan = today.weekFan
        let days = story.story?.days.map(\.dayKey) ?? []
        var text = "fan \(fan.workouts) workouts, \(fan.protein?.days ?? 0) days of protein, \(days.first ?? "-") to \(days.last ?? "-"), story \(story.chapters.map(\.rawValue)), \(story.story?.review.sessionCount ?? 0) workouts, "
            + "\(story.story?.loggedDays.count ?? 0) days eaten, \(story.weightText ?? "no weight"), "
            + "burns \(Int(estimate.kcal)) ±\(Int(estimate.sdKcal ?? 0)) \(estimate.source), "
        if case .change(let proposal) = story.target {
            text += "target \(Int(proposal.currentTargetKcal)) to \(Int(proposal.proposedTargetKcal)): \(WeekStoryTarget.reason(for: proposal))"
            story.onAcceptTargetPressed()
        } else {
            text += "target \(story.target): \(story.sameText)"
            while !story.isOnLastChapter { story.onNextPressed() }
            story.onFinishPressed()
        }
        await TestManagers.eventually(timeout: .seconds(5)) { story.isCompleted }
        #expect(story.isCompleted && router.alerts.isEmpty, "\(router.alerts)")
        await phone.settle()
        return text
    }

    private func progress(on phone: Phone) -> [String] {
        ProgressRange.allCases.map { range in
            let tab = ProgressTab(
                reader: phone.interactor.progressReader(range: range), goal: phone.interactor.currentGoal,
                isGoalReached: phone.interactor.isCurrentGoalReached
            )
            let series = ([tab.weight] + tab.lifts + tab.others).map { series in
                "\(series.name) \(series.figure.map { String(format: "%.1f", $0) } ?? "-") (\(series.change.map { String(format: "%+.1f", $0) } ?? "-")) "
                    + "\(series.points.count) points, \(series.verdict)"
            }
            return "PROGRESS \(range.rawValue)\n  " + series.joined(separator: "\n  ")
        }
    }

    private func stamp() -> String {
        Date().formatted(.verbatim(
            "\(weekday: .abbreviated) \(day: .defaultDigits) \(month: .abbreviated) \(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits) ",
            locale: Locale(identifier: "en_GB"), timeZone: .current, calendar: .current
        ))
    }

    private func write(_ diary: [String]) {
        guard let path = ProcessInfo.processInfo.environment["MONTH_DIARY"] else { return }
        try? diary.joined(separator: "\n").write(toFile: path, atomically: true, encoding: .utf8)
    }
}
