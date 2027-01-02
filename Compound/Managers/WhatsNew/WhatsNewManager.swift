//
//  WhatsNewManager.swift
//  Compound
//
//  Knows which version somebody had before this one, and whether they have been told what changed. Kept on this phone,
//  and only after the yes to keeping data.
//

import Foundation

@Observable
@MainActor
final class WhatsNewManager {

    nonisolated static let recordKey = "whats_new"
    /// The last version that kept no record. Somebody with the yes given and no record had this one.
    static let lastWithoutRecord = AppVersion("1.3.0")
    /// How long the banner stays when it is left alone.
    static let daysShown = 7

    struct Record: Codable, Equatable {
        /// The newest version opened on this phone.
        var version: AppVersion
        /// What they had when they were last told.
        var toldUpTo: AppVersion
        /// When the banner was first on Today.
        var firstShown: Date?
        var isTold: Bool
    }

    let notes: WhatsNewNotes
    let current: AppVersion?
    /// Nil keeps the record in memory only.
    private let defaults: UserDefaults?
    private(set) var record: Record?

    init(notes: WhatsNewNotes, current: AppVersion?, defaults: UserDefaults?) {
        self.notes = notes
        self.current = current
        self.defaults = defaults
        record = defaults?.data(forKey: Self.recordKey).flatMap { try? JSONDecoder().decode(Record.self, from: $0) }
    }

    /// Called once data may be kept. `hadTheApp` is false for somebody who has just agreed for the first time.
    func begin(hadTheApp: Bool) {
        guard let current else { return }
        guard let known = record else {
            let before = hadTheApp ? min(Self.lastWithoutRecord ?? current, current) : current
            save(Record(version: current, toldUpTo: before, isTold: before == current))
            return
        }
        guard current > known.version else { return }
        // Whoever never got to the last news is told of both.
        save(Record(version: current, toldUpTo: known.isTold ? known.version : known.toldUpTo, isTold: false))
    }

    /// What to tell them, until they have opened it, closed it or left it for a week.
    func news(now: Date, calendar: Calendar = .current) -> WhatsNews? {
        guard let record, !record.isTold, let current else { return nil }
        if let first = record.firstShown,
           let last = calendar.date(byAdding: .day, value: Self.daysShown, to: first), now >= last { return nil }
        return notes.news(after: record.toldUpTo, upTo: current)
    }

    func noteShown(now: Date) {
        guard var record, record.firstShown == nil else { return }
        record.firstShown = now
        save(record)
    }

    func markTold() {
        guard var record, !record.isTold else { return }
        record.isTold = true
        save(record)
    }

    private func save(_ record: Record) {
        self.record = record
        defaults?.set(try? JSONEncoder().encode(record), forKey: Self.recordKey)
    }
}

extension WhatsNewManager {
    /// The app's own notes and version. A file that doesn't open leaves the app without news, and a test fails.
    static func live(defaults: UserDefaults?) -> WhatsNewManager {
        WhatsNewManager(
            notes: (try? .bundled()) ?? .empty, current: Utilities.appVersion.flatMap { AppVersion($0) }, defaults: defaults
        )
    }
}

/// What a screen needs to tell somebody what changed.
@MainActor
protocol WhatsNewReading {
    func whatsNews(now: Date) -> WhatsNews?
    func noteWhatsNewShown(now: Date)
    func markWhatsNewTold()
    /// Every version with something to say, newest first, up to the one in use.
    var whatsNewVersions: [WhatsNewVersion] { get }
    var appVersion: AppVersion? { get }
}

extension WhatsNewReading {
    /// For a conformer with nothing to tell.
    func whatsNews(now: Date) -> WhatsNews? { nil }
    func noteWhatsNewShown(now: Date) { }
    func markWhatsNewTold() { }
    var whatsNewVersions: [WhatsNewVersion] { [] }
    var appVersion: AppVersion? { nil }
}

extension CoreInteractor {
    func whatsNews(now: Date) -> WhatsNews? { whatsNewManager.news(now: now) }
    func noteWhatsNewShown(now: Date) { whatsNewManager.noteShown(now: now) }
    func markWhatsNewTold() { whatsNewManager.markTold() }
    var whatsNewVersions: [WhatsNewVersion] {
        whatsNewManager.notes.versions.filter { version in
            !version.changes.isEmpty && whatsNewManager.current.map { version.version <= $0 } ?? true
        }
    }
    var appVersion: AppVersion? { whatsNewManager.current }
}
