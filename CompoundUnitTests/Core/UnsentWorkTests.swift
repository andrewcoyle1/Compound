//
//  UnsentWorkTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

/// Signing out with something on the phone that hasn't gone up, and keeping what a setting was.
@MainActor
struct UnsentWorkTests {

    private final class Interactor: SpyGlobalInteractor, UnsentWorkInteractor {
        /// What each look finds; the last one stays.
        var looks: [UnsentWork] = [.mock]
        private(set) var lookCount = 0

        func unsentWork() async -> UnsentWork {
            lookCount += 1
            return looks.count > 1 ? looks.removeFirst() : looks[0]
        }
    }

    private func presenter(_ interactor: Interactor) -> UnsentWorkPresenter {
        UnsentWorkPresenter(interactor: interactor, delegate: UnsentWorkDelegate(work: .mock, onSignOut: { }), pause: .zero)
    }

    @Test("Test Sending Waits Until It Has All Gone Up")
    func testSending() async {
        let interactor = Interactor()
        interactor.looks = [.mock, UnsentWork(meals: 1), UnsentWork()]
        let presenter = presenter(interactor)

        await presenter.onSendPressed()

        #expect(presenter.work.isEmpty)
        #expect(!presenter.hasFailed && !presenter.isSending)
        #expect(interactor.lookCount == 3)
    }

    @Test("Test It Stops Waiting And Says It Isn't Sent")
    func testNotSent() async {
        let interactor = Interactor()
        let presenter = presenter(interactor)

        await presenter.onSendPressed()

        #expect(presenter.hasFailed && !presenter.isSending)
        #expect(presenter.work == .mock)
        #expect(interactor.lookCount == UnsentWorkPresenter.looks)
    }

    @Test("Test Every Kind Of Value Is Kept As It Was", arguments: [
        SettingValue.flag(true), .flag(false), .option("kilograms"), .hour(18), .rest(RestTimes(heavy: 240, big: 150, small: 60))
    ])
    func testKept(value: SettingValue) {
        #expect(SettingValue(kept: value.kept) == value)
    }

    @Test("Test Something Unreadable Is No Value", arguments: ["", "flag", "hour:six", "rest:1,2", "other:1"])
    func testUnreadable(text: String) {
        #expect(SettingValue(kept: text) == nil)
    }
}
