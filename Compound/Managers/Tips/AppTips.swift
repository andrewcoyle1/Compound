//
//  AppTips.swift
//  Compound
//
//  The tips: each shows at the moment it helps, one a day at most, and goes for good once it is closed, used or has
//  shown three times. The rules are in `TipRules`. Nothing about a tip leaves the phone, so none of it is tracked.
//

import SwiftUI
import TipKit
import WidgetKit

enum AppTip: String, CaseIterable, Sendable {
    case lighterDay, homeScreenLog, privateWorkout
}

/// Under "Not Feeling It?", the day after a skipped workout.
struct LighterDayTip: Tip {
    @Parameter(.transient)
    static var isDue: Bool = false

    var title: Text { Text("A lighter day still counts") }
    var message: Text? { Text("Tap “Not Feeling It?” for half the sets and 10% less weight.") }
    var rules: [Rule] { [#Rule(Self.$isDue) { $0 }] }
    var options: [any TipOption] { [Tips.MaxDisplayCount(AppTips.mostShowings)] }
}

/// On a meal they have had three times or more.
struct HomeScreenLogTip: Tip {
    var times = DaySnapshot.fewestTimes

    @Parameter(.transient)
    static var isDue: Bool = false

    var title: Text { Text("Log this from your Home Screen") }
    var message: Text? { Text("You've had it \(spelled) times. The What's Next widget logs it in one tap.") }
    var image: Image? { Image(systemName: Symbol.widget) }

    /// "three".
    private var spelled: String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .spellOut
        return formatter.string(from: NSNumber(value: times)) ?? times.formatted()
    }

    var actions: [Action] { [Action(id: "how", title: String(localized: "How to Add It"))] }
    var rules: [Rule] { [#Rule(Self.$isDue) { $0 }] }
    var options: [any TipOption] { [Tips.MaxDisplayCount(AppTips.mostShowings)] }
}

/// Over Finish Workout, for somebody with a follower.
struct PrivateWorkoutTip: Tip {
    @Parameter(.transient)
    static var isDue: Bool = false

    var title: Text { Text("Keep this one to yourself") }
    var message: Text? { Text("Tap “Friends See It”. It still counts toward your week and your records.") }
    var rules: [Rule] { [#Rule(Self.$isDue) { $0 }] }
    var options: [any TipOption] { [Tips.MaxDisplayCount(AppTips.mostShowings)] }
}

@MainActor
enum AppTips {
    nonisolated static let mostShowings = 3
    private static var isStarted = false
    /// Shown whatever its rule says, for screenshots.
    private(set) static var forced: AppTip?

    /// Once, after the yes to keeping data: TipKit keeps what was shown in a file on the phone.
    static func start() {
        guard !isStarted else { return }
        isStarted = true
        try? Tips.configure([.displayFrequency(.daily), .datastoreLocation(.applicationDefault)])
    }

    static func startForScreenshots(showing tip: AppTip) {
        guard !isStarted else { return }
        isStarted = true
        forced = tip
        switch tip {
        case .lighterDay: Tips.showTipsForTesting([LighterDayTip.self])
        case .homeScreenLog: Tips.showTipsForTesting([HomeScreenLogTip.self])
        case .privateWorkout: Tips.showTipsForTesting([PrivateWorkoutTip.self])
        }
        try? Tips.configure([.displayFrequency(.immediate)])
    }

    static func set(_ tip: AppTip, isDue: Bool) {
        guard isStarted else { return }
        switch tip {
        case .lighterDay: LighterDayTip.isDue = isDue
        case .homeScreenLog: HomeScreenLogTip.isDue = isDue
        case .privateWorkout: PrivateWorkoutTip.isDue = isDue
        }
    }

    /// They used the thing, so it isn't told again.
    static func retire(_ tip: AppTip) {
        guard isStarted else { return }
        switch tip {
        case .lighterDay: LighterDayTip().invalidate(reason: .actionPerformed)
        case .homeScreenLog: HomeScreenLogTip().invalidate(reason: .actionPerformed)
        case .privateWorkout: PrivateWorkoutTip().invalidate(reason: .actionPerformed)
        }
    }
}

/// What a screen needs to offer a tip.
@MainActor
protocol TipOffering {
    /// Data may be kept, and they have had the app for a week.
    func mayOfferTips(now: Date) -> Bool
    var forcedTip: AppTip? { get }
    func setTip(_ tip: AppTip, isDue: Bool)
    func retireTip(_ tip: AppTip)
    func hasWhatsNextWidget() async -> Bool
    /// False too when it can't be found out.
    func hasFollower() async -> Bool
}

extension TipOffering {
    /// For a conformer without tips.
    func mayOfferTips(now: Date) -> Bool { false }
    var forcedTip: AppTip? { nil }
    func setTip(_ tip: AppTip, isDue: Bool) { }
    func retireTip(_ tip: AppTip) { }
    func hasWhatsNextWidget() async -> Bool { false }
    func hasFollower() async -> Bool { false }
}

extension CoreInteractor {
    func mayOfferTips(now: Date) -> Bool {
        mayKeepData && TipRules.isPastFirstWeek(joined: currentUser?.creationDate, now: now)
    }

    var forcedTip: AppTip? { AppTips.forced }
    func setTip(_ tip: AppTip, isDue: Bool) { AppTips.set(tip, isDue: isDue) }
    func retireTip(_ tip: AppTip) { AppTips.retire(tip) }

    func hasWhatsNextWidget() async -> Bool {
        let kinds = await withCheckedContinuation { (continuation: CheckedContinuation<[String], Never>) in
            WidgetCenter.shared.getCurrentConfigurations { result in
                continuation.resume(returning: ((try? result.get()) ?? []).map(\.kind))
            }
        }
        return kinds.contains(DaySnapshotStore.widgetKind)
    }

    func hasFollower() async -> Bool {
        guard let userId = currentUser?.userId, !isOffline else { return false }
        return (try? await fetchFollowers(userId: userId))?.isEmpty == false
    }
}
