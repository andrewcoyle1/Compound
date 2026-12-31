//
//  RememberedTests.swift
//  CompoundUnitTests
//

import Foundation
import Observation
import Testing
@testable import Compound

/// Keeping a figure must never show an old one: that is what these hold it to.
@MainActor
struct RememberedTests {

    @Observable
    @MainActor
    final class Log {
        var kilograms: [Double] = [80]
        var unrelated = 0
    }

    private let log = Log()
    private let noon = Date(timeIntervalSince1970: 1_798_632_000)

    @Test("Test A Figure Is Worked Out Once Until What It Read Changes")
    func testKeptUntilAChange() {
        let remembered = Remembered<Double>()
        var worked = 0
        func total() -> Double {
            remembered.value(on: noon) {
                worked += 1
                return log.kilograms.reduce(0, +)
            }
        }
        #expect(total() == 80)
        #expect(total() == 80)
        log.unrelated += 1
        #expect(total() == 80)
        #expect(worked == 1)
        // Straight after the change, with nothing awaited between.
        log.kilograms.append(20)
        #expect(total() == 100)
        log.kilograms.append(5)
        #expect(total() == 105)
        #expect(worked == 3)
    }

    @Test("Test Another Day Or Another Question Is Worked Out Afresh")
    func testDayAndKey() {
        let remembered = Remembered<Int>()
        var worked = 0
        func ask(_ date: Date, _ key: String) { _ = remembered.value(on: date, for: key) { worked += 1; return worked } }
        ask(noon, "a")
        ask(noon.addingTimeInterval(60), "a")
        #expect(worked == 1)
        ask(noon, "b")
        #expect(worked == 2)
        ask(noon.addingTimeInterval(86_400), "b")
        #expect(worked == 3)
    }

    @Test("Test Whoever Showed A Kept Figure Is Told When It Changes")
    func testReadersAreTold() {
        let outer = Remembered<Double>()
        let inner = Remembered<Double>()
        func figure() -> Double { outer.value(on: noon) { inner.value(on: noon) { log.kilograms.reduce(0, +) } * 2 } }
        #expect(figure() == 160)
        // The second reader gets the kept figure and never touches the log itself.
        let told = Told()
        withObservationTracking { _ = figure() } onChange: { MainActor.assumeIsolated { told.count += 1 } }
        log.kilograms = [90]
        #expect(told.count == 1)
        #expect(figure() == 180)
    }

    @MainActor
    final class Told { var count = 0 }
}
