//
//  FakeClock.swift
//  CompoundUnitTests
//
//  The clock in scripts/fake-clock, when the run has loaded it. See docs/specs/swiftui/building.md,
//  "A month of use".
//

import Foundation
import Testing
@testable import Compound

enum FakeClock {
    private typealias Setter = @convention(c) (Double) -> Void

    private nonisolated(unsafe) static let setter: Setter? = {
        // RTLD_DEFAULT: wherever it is loaded.
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "fake_clock_set") else { return nil }
        return unsafeBitCast(symbol, to: Setter.self)
    }()

    static var isLoaded: Bool { setter != nil }

    static func set(_ date: Date) { setter?(date.timeIntervalSince1970) }
}

@Suite(.serialized, .enabled(if: FakeClock.isLoaded))
struct FakeClockTests {
    @Test("Every way the app reads the time reads the clock that was set")
    func allReadsMove() {
        let chosen = Date(timeIntervalSince1970: 1_800_000_000)
        FakeClock.set(chosen)
        #expect(abs(Date().timeIntervalSince(chosen)) < 5)
        #expect(abs(Date.now.timeIntervalSince(chosen)) < 5)
        #expect(abs(NSDate().timeIntervalSince(chosen)) < 5)
        #expect(abs(CFAbsoluteTimeGetCurrent() - chosen.timeIntervalSinceReferenceDate) < 5)
        #expect(Calendar.current.isDateInToday(chosen))
    }
}
