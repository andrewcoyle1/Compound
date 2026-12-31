//
//  JustNowLog.swift
//  Compound
//
//  What the app did by itself lately, so that somebody bothered by it can point at the thing instead of
//  naming it. Kept on this phone for a day and sent nowhere.
//

import Foundation

struct JustNowEvent: Codable, Equatable, Identifiable {
    enum Kind: String, Codable, CaseIterable {
        case beeped, buzzed, keptScreenOn

        /// The setting that stops it.
        var key: SettingKey {
            switch self {
            case .beeped: .restSound
            case .buzzed: .restTap
            case .keptScreenOn: .screenOn
            }
        }
    }

    let kind: Kind
    let date: Date

    var id: String { kind.rawValue }
}

struct JustNowLog {
    static var shared: JustNowLog { JustNowLog(defaults: .standard) }

    let defaults: UserDefaults

    private static let key = "settings.justNow"
    private static let lasts: TimeInterval = 24 * 60 * 60

    /// The last time of each, newest first.
    func events(now: Date = .now) -> [JustNowEvent] {
        guard let data = defaults.data(forKey: Self.key),
              let events = try? JSONDecoder().decode([JustNowEvent].self, from: data) else { return [] }
        return events
            .filter { (0...Self.lasts).contains(now.timeIntervalSince($0.date)) }
            .sorted { $0.date > $1.date }
    }

    func add(_ kind: JustNowEvent.Kind, at date: Date = .now) {
        let events = [JustNowEvent(kind: kind, date: date)] + self.events(now: date).filter { $0.kind != kind }
        guard let data = try? JSONEncoder().encode(events) else { return }
        defaults.set(data, forKey: Self.key)
    }
}
