//
//  WhatsNewTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
import UIKit
@testable import Compound

/// What changed in a version, and who is told of it.
@MainActor
struct WhatsNewTests {

    private func version(_ text: String) throws -> AppVersion { try #require(AppVersion(text)) }

    private func change(_ id: String, _ kind: WhatsNewChange.Kind) -> WhatsNewChange {
        WhatsNewChange(id: id, kind: kind, title: .init(english: id, spanish: id))
    }

    private func notes(_ versions: [(String, [WhatsNewChange])]) throws -> WhatsNewNotes {
        WhatsNewNotes(versions: try versions.map { WhatsNewVersion(version: try version($0.0), date: "2027-01", changes: $0.1) })
    }

    // MARK: - The file in the app

    @Test("Test The File In The App Opens, And Every Picture In It Is There")
    func testTheFileOpens() throws {
        let notes = try WhatsNewNotes.bundled()
        #expect(!notes.versions.isEmpty)
        for change in notes.versions.flatMap(\.big) {
            let picture = try #require(WhatsNewPicture(change.picture), "\(change.id)")
            if case .symbol(let name) = picture { #expect(UIImage(systemName: name) != nil, "\(name)") }
            #expect(change.short != nil && change.detail != nil)
        }
    }

    @Test("Test The Newest Notes Are For This Version")
    func testTheNewestNotesAreForThisVersion() throws {
        let current = try #require(Utilities.appVersion.flatMap { AppVersion($0) })
        #expect(try WhatsNewNotes.bundled().versions.first?.version == current)
    }

    @Test("Test Words Come In Spanish And English")
    func testWordsComeInBothLanguages() {
        let words = WhatsNewWords(english: "Close", spanish: "Cerrar")
        #expect(words.text(in: "es-419") == "Cerrar")
        #expect(words.text(in: "en") == "Close")
        #expect(words.text(in: nil) == "Close")
    }

    // MARK: - Versions

    @Test("Test Versions Compare By Number")
    func testVersionsCompareByNumber() throws {
        #expect(try version("1.10.0") > version("1.9.9"))
        #expect(try version("1.4") == version("1.4.0"))
        #expect(AppVersion("1.4b") == nil)
        #expect(AppVersion("") == nil)
    }

    // MARK: - What is told

    @Test("Test Skipping Versions Still Shows Three, The Newest First")
    func testSkippingVersionsShowsThree() throws {
        let notes = try notes([
            ("1.5.0", [change("a", .big), change("b", .big), change("c", .small)]),
            ("1.4.0", [change("d", .big), change("e", .big)]),
            ("1.3.0", [change("old", .big)])
        ])
        let news = try #require(notes.news(after: version("1.3.0"), upTo: version("1.5.0")))
        #expect(news.highlights.map(\.id) == ["a", "b", "d"])
        #expect(news.smaller.map(\.id) == ["c", "e"])
    }

    @Test("Test Fixes Alone Are No News")
    func testFixesAloneAreNoNews() throws {
        let notes = try notes([("1.4.1", [change("a", .fix)]), ("1.4.0", [change("b", .big)])])
        #expect(try notes.news(after: version("1.4.0"), upTo: version("1.4.1")) == nil)
    }

    // MARK: - Who is told

    private func manager(at current: String = "1.4.0", defaults: UserDefaults? = nil) throws -> WhatsNewManager {
        let notes = try notes([("1.5.0", [change("c", .big)]), ("1.4.0", [change("b", .big)]), ("1.3.0", [change("a", .big)])])
        return WhatsNewManager(notes: notes, current: try version(current), defaults: defaults)
    }

    @Test("Test Somebody New Is Told Nothing, And Somebody Who Had The App Is")
    func testWhoIsTold() throws {
        let new = try manager()
        new.begin(hadTheApp: false)
        #expect(new.news(now: .now) == nil)

        let updated = try manager()
        #expect(updated.news(now: .now) == nil)
        updated.begin(hadTheApp: true)
        #expect(updated.news(now: .now)?.highlights.map(\.id) == ["b"])
        updated.markTold()
        #expect(updated.news(now: .now) == nil)
    }

    @Test("Test Left Alone, It Goes A Week After It Was First Shown")
    func testItGoesAfterAWeek() throws {
        let manager = try manager()
        manager.begin(hadTheApp: true)
        let first = Date(timeIntervalSince1970: 1_800_000_000)
        manager.noteShown(now: first)
        manager.noteShown(now: first.addingTimeInterval(3 * 86_400))
        #expect(manager.news(now: first.addingTimeInterval(6 * 86_400)) != nil)
        #expect(manager.news(now: first.addingTimeInterval(8 * 86_400)) == nil)
    }

    @Test("Test The Next Version Tells Again, With What Was Never Read")
    func testTheNextVersionTellsAgain() throws {
        let defaults = TestManagers.scratchDefaults("whatsNew")
        try manager(defaults: defaults).begin(hadTheApp: true)

        let unread = try manager(at: "1.5.0", defaults: defaults)
        unread.begin(hadTheApp: true)
        #expect(unread.news(now: .now)?.highlights.map(\.id) == ["c", "b"])
        unread.markTold()

        let again = try manager(at: "1.5.0", defaults: defaults)
        again.begin(hadTheApp: true)
        #expect(again.news(now: .now) == nil)
    }

    @Test("Test The Next Version Tells Only Its Own Once The Last Was Read")
    func testTheNextVersionTellsOnlyItsOwn() throws {
        let defaults = TestManagers.scratchDefaults("whatsNewRead")
        let before = try manager(defaults: defaults)
        before.begin(hadTheApp: false)

        let after = try manager(at: "1.5.0", defaults: defaults)
        after.begin(hadTheApp: true)
        #expect(after.news(now: .now)?.highlights.map(\.id) == ["c"])
    }

    // MARK: - The sheet

    private final class Router: SpyScreenRouter, WhatsNewRouter {
        private(set) var opened: [String] = []
        func showWhatsNewVersionsView() { opened.append("versions") }
        func showAddWidgetView() { opened.append("addWidget") }
    }

    private final class Interactor: SpyGlobalInteractor, WhatsNewInteractor { }

    @Test("Test A Change Opens Its Screen")
    func testAChangeOpensItsScreen() {
        let router = Router()
        var tabs: [DeepLink.Tab] = []
        let presenter = WhatsNewPresenter(
            interactor: Interactor(), router: router, delegate: WhatsNewDelegate(news: .sample), openTab: { tabs.append($0) }
        )
        presenter.onOpen(.addWidget)
        presenter.onSmallerPressed()
        presenter.onOpen(.social)
        #expect(router.opened == ["addWidget", "versions"])
        #expect(tabs == [.social])
    }
}
