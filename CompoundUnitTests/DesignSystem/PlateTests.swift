//
//  PlateTests.swift
//  CompoundUnitTests
//
//  The plates style's arithmetic: which value a ruler's mark is, what a keypad has typed, how many
//  plates go across, and a trend's scale.
//

import Testing
import Foundation
@testable import Compound

struct RulerScaleTests {

    private let weight = RulerScale.bodyWeight

    @Test func marksAndValuesRoundTrip() {
        for value in [20, 60.3, 82.4, 99.9, 400] {
            #expect(weight.value(at: weight.mark(for: value)) == value)
        }
    }

    @Test func everyTenthIsExact() {
        for mark in 0...weight.lastMark {
            let written = weight.value(at: mark).formatted(.number.precision(.fractionLength(0...6)).grouping(.never).locale(Locale(identifier: "en_US")))
            #expect(written.count <= 5, "\(written)")
        }
    }

    @Test func holdsInsideTheRange() {
        #expect(weight.value(at: weight.mark(for: 5)) == 20)
        #expect(weight.value(at: weight.mark(for: 900)) == 400)
        #expect(weight.value(at: -3) == 20)
        #expect(weight.value(at: .max) == 400)
        #expect(weight.mark(for: .nan) == 0)
        #expect(weight.mark(for: .infinity) == 0)
    }

    @Test func numbersFallOnWholeValues() {
        let scale = RulerScale(range: 20.5...30, step: 0.1, marksPerNumber: 10)
        let numbered = (0...30).filter { scale.isNumbered($0) }.map { scale.value(at: $0) }
        #expect(numbered == [21, 22, 23])
    }

    @Test func numbersFollowTheStep() {
        let plates = RulerScale(range: 0...300, step: 2.5, marksPerNumber: 4)
        let numbered = (0...12).filter { plates.isNumbered($0) }.map { plates.value(at: $0) }
        #expect(numbered == [0, 10, 20, 30])
    }

    @Test func aRangeThatIsNotWholeStepsStopsAtTheLastOne() {
        let scale = RulerScale(range: 0...11, step: 2.5, marksPerNumber: 2)
        #expect(scale.lastMark == 4)
        #expect(scale.value(at: 9) == 10)
        #expect(scale.mark(for: 11) == 4)
    }

    @Test func drawsOnlyWhatIsInSight() {
        let marks = weight.visibleMarks(offset: 11 * 1000, width: 400, gap: 11)
        #expect(marks.contains(1000))
        #expect(marks.count < 45)
        #expect(weight.visibleMarks(offset: -500, width: 400, gap: 11).lowerBound == 0)
        #expect(weight.visibleMarks(offset: 1_000_000, width: 400, gap: 11).upperBound == weight.lastMark)
    }
}

struct KeypadEntryTests {

    private func typing(_ keys: [KeypadEntry.Key], from value: Double = 60, fractionDigits: Int = 2) -> KeypadEntry {
        var entry = KeypadEntry(value, fractionDigits: fractionDigits)
        for key in keys { entry.press(key) }
        return entry
    }

    @Test func opensOnTheValue() {
        #expect(KeypadEntry(62.5, fractionDigits: 2).text == "62.5")
        #expect(KeypadEntry(1200, fractionDigits: 0).text == "1200")
    }

    @Test func theFirstDigitReplacesIt() {
        #expect(typing([.digit(8), .digit(0)]).value == 80)
        #expect(typing([.point, .digit(5)]).value == 0.5)
        #expect(typing([.delete]).value == 0)
    }

    @Test func aFurtherDeleteTakesOneDigit() {
        #expect(typing([.digit(8), .digit(2), .delete]).text == "8")
        #expect(typing([.digit(8), .delete]).text == "0")
        #expect(typing([.digit(8), .delete, .digit(7)]).text == "7")
    }

    @Test func holdsToItsDigits() {
        #expect(typing([.digit(1), .point, .digit(2), .digit(5), .digit(9)]).text == "1.25")
        #expect(typing([.digit(1), .digit(2), .digit(3), .digit(4), .digit(5)]).text == "1234")
        #expect(typing([.digit(8), .point], fractionDigits: 0).text == "8")
        #expect(typing([.digit(8), .point, .point]).text == "8.")
    }

    @Test func aKeyThatDoesNothingSaysSo() {
        var entry = typing([.digit(1), .point])
        let second = entry.press(.point)
        let five = entry.press(.digit(5))
        #expect(!second)
        #expect(five)
    }

    @Test func writesTheLocalesPoint() {
        #expect(typing([.digit(8), .point, .digit(5)]).display(locale: Locale(identifier: "es_ES")) == "8,5")
    }
}

struct PlateLayoutTests {

    @Test func twoAcrossOnAnIPhoneAndUpToFourOnAnIPad() {
        #expect(PlateLayout.across(361, columns: 2, isLargeText: false) == 2)
        #expect(PlateLayout.across(700, columns: 2, isLargeText: false) == 3)
        #expect(PlateLayout.across(1100, columns: 2, isLargeText: false) == 4)
        #expect(PlateLayout.across(.infinity, columns: 2, isLargeText: false) == 2)
    }

    @Test func noPlateIsLeftAloneOnAWideScreensLastRow() {
        #expect(PlateLayout.evened(3, columns: 2, count: 4) == 2)
        #expect(PlateLayout.evened(4, columns: 2, count: 5) == 3)
        #expect(PlateLayout.evened(3, columns: 2, count: 6) == 3)
        // Seven leave one alone either way, and an iPhone's two across stay as they are.
        #expect(PlateLayout.evened(3, columns: 2, count: 7) == 3)
        #expect(PlateLayout.evened(2, columns: 2, count: 3) == 2)
        // Two fill the row, except one over the other at the large text sizes.
        #expect(PlateLayout.evened(3, columns: 2, count: 2) == 2)
        #expect(PlateLayout.evened(1, columns: 2, count: 2) == 1)
    }

    @Test func fewerAcrossWhenTheTextIsLarge() {
        #expect(PlateLayout.across(361, columns: 2, isLargeText: true) == 1)
        #expect(PlateLayout.across(361, columns: 4, isLargeText: true) == 2)
        #expect(PlateLayout.across(361, columns: 3, isLargeText: false) == 3)
    }

    @Test func onlyTheFirstTwelveWaitTheirTurn() {
        #expect(PlateTiming.delay(0) == 0)
        #expect(PlateTiming.delay(12) == PlateTiming.delay(40))
    }
}

struct TrendScaleTests {

    @Test func aFlatLineIsNotACliff() {
        let domain = TrendScale.domain([82.4, 82.4], leastSpan: 1)
        #expect(domain.contains(82.4))
        #expect(domain.upperBound - domain.lowerBound >= 1)
    }

    @Test func holdsEveryValue() {
        let domain = TrendScale.domain([80, 90, 85], leastSpan: 1)
        #expect(domain.contains(80) && domain.contains(90))
        #expect(TrendScale.domain([], leastSpan: 1) == 0...1)
    }

    @Test func findsTheNearestPoint() {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        let points = [0.0, 100, 200].map { TrendPoint(date: start.addingTimeInterval($0), value: $0) }
        #expect(TrendScale.nearest(to: start.addingTimeInterval(140), in: points)?.value == 100)
        #expect(TrendScale.nearest(to: start, in: []) == nil)
    }
}
