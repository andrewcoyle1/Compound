//
//  RacePlanTestPresenter.swift
//  Compound
//

import SwiftUI

/// What a threshold test came to, and the threshold it gives. Taking it is a choice: the test counts as done either way.
@Observable
@MainActor
final class RacePlanTestPresenter {

    private let interactor: RacePlanInteractor
    private let router: RacePlanRouter
    private let delegate: RacePlanSessionDelegate
    private let now: () -> Date

    let sport: PlanSport
    /// The threshold until now.
    let was: Double?
    /// A ride's average watts, or the metres of the longer effort.
    var longer: Int
    /// The metres of the shorter effort. A ride has one effort.
    var shorter: Int
    private(set) var isSaving = false

    init(
        interactor: RacePlanInteractor, router: RacePlanRouter, delegate: RacePlanSessionDelegate,
        now: @escaping () -> Date = { Date() }
    ) {
        self.interactor = interactor
        self.router = router
        self.delegate = delegate
        self.now = now
        let plan = interactor.racePlan
        let week = plan?.weeks.first { $0.id == delegate.weekId }?.week
        sport = week.flatMap { $0.sessions.indices.contains(delegate.index) ? $0.sessions[delegate.index].kind.sport : nil } ?? .ride
        was = plan?.record.thresholds?[sport]
        let start = Self.start(sport, was)
        longer = start.longer
        shorter = start.shorter
    }

    func onViewAppear() {
        interactor.trackScreenEvent(event: AnyLoggableEvent(eventName: "RacePlanTestView_Appear"))
    }

    // MARK: - Where the figures start

    private struct Efforts {
        let longer: Int
        let shorter: Int
    }

    /// What the two efforts would be at the threshold held now, so that little has to be changed and nothing changed gives the
    /// same threshold back. The metres kept in hand for the last of an effort, and where someone without a threshold starts,
    /// are Compound's own choices.
    private static func start(_ sport: PlanSport, _ was: Double?) -> Efforts {
        let minutes = PlanWorkoutRules.test[sport].efforts
        func efforts(per length: Double, pace: Double, inHand: Double) -> Efforts {
            func meters(_ effort: Int) -> Double { Double(effort * 60) / pace * length }
            let shorter = Int((meters(minutes[1]) + inHand).rounded())
            return Efforts(longer: shorter + Int((meters(minutes[0]) - meters(minutes[1])).rounded()), shorter: shorter)
        }
        switch sport {
        case .ride: return Efforts(longer: was.map { Int(($0 / 0.95).rounded()) } ?? 150, shorter: 0)
        case .swim: return efforts(per: 100, pace: was ?? 130, inHand: 20)
        case .run: return efforts(per: 1_000, pace: was ?? 360, inHand: 150)
        }
    }

    var step: Int {
        switch sport {
        case .swim: 5
        case .ride: 1
        case .run: 10
        }
    }

    var range: ClosedRange<Int> { sport == .ride ? 40...700 : 50...6_000 }

    /// Minutes of each all-out effort, the longer first.
    var minutes: [Int] { PlanWorkoutRules.test[sport].efforts }

    // MARK: - The threshold

    /// Nil when the figures can't both be right.
    var result: Int? {
        guard sport != .ride else { return longer > 0 ? PlanTests.ftp(fromTwentyMinutes: Double(longer)) : nil }
        return PlanTests.thresholdPace(
            longer: PlanTests.Effort(meters: Double(longer), seconds: Double(minutes[0] * 60)),
            shorter: PlanTests.Effort(meters: Double(shorter), seconds: Double(minutes[1] * 60)),
            per: sport == .swim ? 100 : 1_000
        )
    }

    var wording: PlanWording { PlanWording(user: interactor.currentUser) }

    private func figure(_ value: Double) -> String {
        sport == .ride ? Int(value.rounded()).formatted(.number.locale(wording.locale)) : wording.pace(Int(value.rounded()), sport, hasUnit: false)
    }

    var unit: String { sport == .ride ? "W" : wording.paceUnit(sport) }
    var resultFigure: String { result.map { figure(Double($0)) } ?? Format.placeholder }
    var wasWords: String? { was.map { String(localized: "was \(figure($0))") } }

    var title: String {
        switch sport {
        case .swim: String(localized: "Your swim test")
        case .ride: String(localized: "Your ride test")
        case .run: String(localized: "Your run test")
        }
    }

    var subtitle: String {
        sport == .ride
            ? String(localized: "\(minutes[0]) minutes all out.")
            : String(localized: "\(minutes[0]) minutes and \(minutes[1]) minutes all out.")
    }

    func unit(ofEffort index: Int) -> String {
        sport == .ride ? String(localized: "average watts") : String(localized: "meters in the \(minutes[index]) minutes")
    }

    var explanation: String {
        switch sport {
        case .ride: String(localized: "95% of the 20 minutes. Your next rides use it. It is an estimate, and can be some watts off.")
        case .swim: String(localized: "The pace the two swims point to. Your next swims use it. It is an estimate.")
        case .run: String(localized: "The pace the two runs point to. Your next runs use it. It is an estimate.")
        }
    }

    var useTitle: String {
        result == nil ? String(localized: "Use It") : String(localized: "Use \(sport == .ride ? "\(resultFigure) W" : resultFigure)")
    }

    /// Nothing to choose between when the test gives the threshold there is.
    var isSame: Bool { result != nil && result == was.map { Int($0.rounded()) } }

    var keepTitle: String {
        was.map { String(localized: "Keep \(figure($0))") } ?? String(localized: "Don’t Use It")
    }

    // MARK: - Saving

    func onUsePressed() async {
        guard let result else { return }
        await finish(using: Double(result), name: "Test") { day in
            try await self.interactor.saveThresholdTest(of: self.sport, value: Double(result), on: day)
        }
    }

    /// The test is done, and the zones stay where they were.
    func onKeepPressed() async {
        await finish(using: result.map(Double.init), name: "TestKeep") { _ in }
    }

    private func finish(using value: Double?, name: String, then: (String) async throws -> Void) async {
        guard !isSaving, let userId = interactor.userId, let plan = interactor.racePlan,
              let week = plan.weeks.first(where: { $0.id == delegate.weekId }),
              let planned = interactor.shownWeek(week, of: plan).planned(at: delegate.index) else { return }
        isSaving = true
        defer { isSaving = false }
        let session = CardioSession(doing: planned, sport, in: week, userId: userId, now: now(), testResult: value)
        let isSaved = await router.saving(name, for: interactor) {
            // Saved once, should the threshold after it fail and be tried again.
            if planned.done == nil { try await interactor.saveCardioSession(session) }
            try await then(planned.done?.day ?? session.day)
        }
        if isSaved { router.dismissEnvironment() }
    }
}
