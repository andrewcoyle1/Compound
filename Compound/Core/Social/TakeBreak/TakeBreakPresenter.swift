//
//  TakeBreakPresenter.swift
//  Compound
//

import SwiftUI

@MainActor
protocol TakeBreakInteractor: GlobalInteractor, TrainingBreaking { }

extension CoreInteractor: TakeBreakInteractor { }

@MainActor
protocol TakeBreakRouter: GlobalRouter { }

extension CoreRouter: TakeBreakRouter { }

/// How long someone is away. Nothing asks why.
@Observable
@MainActor
final class TakeBreakPresenter {

    /// In days. Compound's own choices.
    static let lengths = [7, 14, 30]

    private let interactor: TakeBreakInteractor
    private let router: TakeBreakRouter
    private let calendar: Calendar
    private let today: Date
    private(set) var isSaving = false

    /// The day back.
    var back: Date

    init(interactor: TakeBreakInteractor, router: TakeBreakRouter, now: Date = .now, calendar: Calendar = .current) {
        self.interactor = interactor
        self.router = router
        self.calendar = calendar
        let today = calendar.startOfDay(for: now)
        self.today = today
        back = calendar.date(byAdding: .day, value: 14, to: today) ?? today
    }

    /// One of `lengths`, or how many days until another day that was picked.
    var days: Int {
        get { calendar.dateComponents([.day], from: today, to: calendar.startOfDay(for: back)).day ?? 0 }
        set { back = day(newValue) }
    }

    /// From tomorrow, for a year.
    var range: ClosedRange<Date> { day(1)...day(TrainingBreak.longestDays) }

    private func day(_ days: Int) -> Date { calendar.date(byAdding: .day, value: days, to: today) ?? today }

    static func lengthText(_ days: Int) -> String {
        switch days {
        case 7: String(localized: "1 Week")
        case 14: String(localized: "2 Weeks")
        default: String(localized: "30 Days")
        }
    }

    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear)
    }

    func onClosePressed() {
        router.dismissScreen()
    }

    func onStartPressed() {
        guard !isSaving else { return }
        isSaving = true
        Task {
            do {
                try await interactor.startBreak(until: back)
                interactor.playHaptic(option: .success)
                router.dismissScreen()
            } catch {
                isSaving = false
                interactor.trackEvent(event: Event.startFail(error: error))
                router.showAlert(title: String(localized: "Unable to Start Your Break"), error: error)
            }
        }
    }

    /// That someone took a break isn't sent: only the screen, and a failure.
    enum Event: LoggableEvent {
        case onAppear
        case startFail(error: Error)

        var eventName: String {
            switch self {
            case .onAppear: "TakeBreakView_Appear"
            case .startFail: "TakeBreakView_Start_Fail"
            }
        }

        var parameters: [String: Any]? {
            if case .startFail(let error) = self { return error.eventParameters }
            return nil
        }

        var type: LogType {
            if case .startFail = self { return .severe }
            return .analytic
        }
    }
}
