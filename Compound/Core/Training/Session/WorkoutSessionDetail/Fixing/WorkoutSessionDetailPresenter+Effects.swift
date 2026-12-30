//
//  WorkoutSessionDetailPresenter+Effects.swift
//  Compound
//
//  What a fix does outside the workout: the next weight, the week it counts in and Strava's copy. And
//  weights that look like pounds.
//

import SwiftUI

/// The weight suggested next time, before a fix and after it.
struct NextWeightChange: Equatable {
    let exerciseId: String
    let beforeKg: Double
    let afterKg: Double
}

extension WorkoutSessionDetailPresenter {

    // MARK: - Next time

    /// Worked out again for each change of the draft; `nil` while next time stays as it is.
    func readNextWeight(in session: WorkoutSessionModel) async {
        fixing.next = nil
        guard let exercise = draftExercise(in: session), hasDraftChanges(in: session) else { return }
        // The rulers send a value for every mark: only the one they stop on is worked out.
        try? await Task.sleep(for: .milliseconds(150))
        guard !Task.isCancelled,
              let before = await interactor.nextWeightKg(of: exercise, with: session),
              let after = await interactor.nextWeightKg(of: exercise, with: preview(of: session)),
              !Task.isCancelled, abs(before - after) > 0.01 else { return }
        fixing.next = NextWeightChange(exerciseId: exercise.id, beforeKg: before, afterKg: after)
    }

    /// "Next time: 80 kg, was 82.5 kg"
    func nextText(in session: WorkoutSessionModel) -> String? {
        guard let next = fixing.next, let exercise = draftExercise(in: session), exercise.id == next.exerciseId else { return nil }
        let unit = units(for: exercise).weightUnit
        return String(localized: "Next time: \(Format.weight(kg: next.afterKg, unit: unit)), was \(Format.weight(kg: next.beforeKg, unit: unit))")
    }

    // MARK: - Strava

    /// Strava's copy is changed with this one.
    func isOnStrava(_ session: WorkoutSessionModel) -> Bool {
        interactor.stravaIsConnected && stravaLink(session: session) != nil
    }

    // MARK: - The week

    /// Moved to another week: what each of the two comes to. `nil` in the same week.
    func weekMove(of session: WorkoutSessionModel, to start: Date, now: Date = Date(), calendar: Calendar = .current) -> WeekMove? {
        guard !calendar.isDate(start, equalTo: session.dateCreated, toGranularity: .weekOfYear) else { return nil }
        let history = interactor.workoutSessions(authoredBy: session.authorId)
        func count(_ date: Date) -> Int {
            CircleWeek.sessionCount(of: session.authorId, inWeekOf: date, sessions: history, calendar: calendar)
        }
        return WeekMove(
            joined: start,
            joinedCount: count(start) + 1,
            left: session.dateCreated,
            leftCount: max(0, count(session.dateCreated) - 1),
            goal: interactor.currentUser.map(CircleWeek.goal) ?? CircleWeek.defaultGoal,
            isToLastWeek: calendar.date(byAdding: .weekOfYear, value: -1, to: now).map {
                calendar.isDate(start, equalTo: $0, toGranularity: .weekOfYear)
            } ?? false
        )
    }

    struct WeekMove: Equatable {
        let joined: Date
        let joinedCount: Int
        let left: Date
        let leftCount: Int
        let goal: Int
        let isToLastWeek: Bool

        var title: String {
            isToLastWeek ? String(localized: "It moves to last week") : String(localized: "It moves to another week")
        }

        var detail: String {
            String(localized: "That week comes to \(joinedCount) of \(goal). The one it leaves goes down to \(leftCount) of \(goal).")
        }
    }

    // MARK: - Pounds in a kilo gym

    func poundsSlip(in session: WorkoutSessionModel) -> PoundsSlip? {
        guard isAuthor(sessionAuthorId: session.authorId), !defaults.bool(forKey: Self.reallyKilogramsKey(session.id)) else { return nil }
        return PoundsSlip.find(in: session, history: interactor.workoutSessions(authoredBy: session.authorId)) {
            units(for: $0).weightUnit == .kilograms
        }
    }

    func onPoundsPressed() {
        interactor.playHaptic(option: .selection)
        fixing.sheet = .pounds
    }

    func onWerePoundsPressed(_ slip: PoundsSlip, session: Binding<WorkoutSessionModel>) {
        apply(to: session) { slip.fix(&$0) }
        fixing.sheet = nil
    }

    func onWereKilogramsPressed(session: WorkoutSessionModel) {
        defaults.set(true, forKey: Self.reallyKilogramsKey(session.id))
        fixing.sheet = nil
    }

    private static func reallyKilogramsKey(_ sessionId: String) -> String { "workout_really_kilograms_\(sessionId)" }
}

/// "Were these pounds?"
struct FixPoundsSheet: View {
    let presenter: WorkoutSessionDetailPresenter
    @Binding var session: WorkoutSessionModel

    @State private var isPounds = true

    var body: some View {
        if let slip = presenter.poundsSlip(in: session) {
            let typed = slip.typed.formatted(.number.precision(.fractionLength(0...2)))
            SheetFrame {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text("Were These Pounds?").plateFont(.title).accessibilityAddTraits(.isHeader)
                    Text("You logged \(typed) for \(slip.exerciseName). Your best before was \(Format.weight(kg: slip.bestKg, unit: .kilograms)).")
                        .plateFont(.body)
                        .foregroundStyle(.inkSecondary)
                }
                PlateGrid {
                    ChoicePlate(
                        title: String(localized: "\(typed) lb"),
                        detail: String(localized: "that is \(Format.weight(kg: slip.meantKg, unit: .kilograms))"),
                        symbol: Symbol.weight, isPicked: isPounds
                    ) { isPounds = true }
                    ChoicePlate(
                        title: String(localized: "\(typed) kg"), detail: String(localized: "as it is"),
                        symbol: Symbol.weight, isPicked: !isPounds
                    ) { isPounds = false }
                }
                ProgressNote(
                    symbol: Symbol.set,
                    title: String(localized: "\(slip.weights.count) sets"),
                    detail: slip.weights.map { $0.formatted(.number.precision(.fractionLength(0...2))) }.joined(separator: ", ")
                )
            }
            .footAction(isPounds ? String(localized: "They Were Pounds") : String(localized: "They Were Kilograms"), symbol: Symbol.selected) {
                if isPounds {
                    presenter.onWerePoundsPressed(slip, session: $session)
                } else {
                    presenter.onWereKilogramsPressed(session: session)
                }
            }
        }
    }
}
