//
//  ShortFoodDayParityTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
@testable import Compound

/// The Swift copy of `maths/src/shortFoodDay.ts` against the cases both read.
struct ShortFoodDayParityTests {

    private struct Fixture: Decodable {
        struct Case<Input: Decodable, Expected: Decodable>: Decodable {
            let name: String
            let input: Input
            let expected: Expected
        }
        struct Past: Decodable {
            let daysBefore: Int
            let kcal: Double
            let meals: [String]?
        }
        struct Day: Decodable {
            let kcal: Double
            let target: Double?
            let meals: [String]?
            let past: [Past]
        }
        struct Finding: Decodable {
            let asks: Bool
            let usual: Double?
            let missing: [String]
        }
        struct Answer: Decodable {
            let daysAgo: Int
            let answer: String
        }
        struct Figures: Decodable {
            let kcal: Double
            let protein: Double
            let carbs: Double
            let fat: Double

            var target: DailyMacroTarget {
                DailyMacroTarget(calories: kcal, proteinGrams: protein, carbGrams: carbs, fatGrams: fat)
            }
        }

        let shortDay: [Case<Day, Finding>]
        let rests: [Case<[Answer], Bool>]
        let usualMeal: [Case<[Figures], Figures?>]
    }

    private func fixture() throws -> Fixture {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("contracts/fixtures/short-food-day-parity.json")
        return try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
    }

    private func meals(_ names: [String]?) -> [ShortFoodDay.MainMeal]? {
        names.map { $0.compactMap(ShortFoodDay.MainMeal.init(rawValue:)) }
    }

    @Test("Test The Question Comes On The Same Days As The Shared Maths")
    func testShortDay() throws {
        let cases = try fixture().shortDay
        #expect(cases.count > 10)
        for day in cases {
            let finding = ShortFoodDay.find(
                kcal: day.input.kcal, target: day.input.target, meals: meals(day.input.meals),
                past: day.input.past.map { ShortFoodDay.PastDay(daysBefore: $0.daysBefore, kcal: $0.kcal, meals: meals($0.meals)) }
            )
            #expect(finding.asks == day.expected.asks, "\(day.name)")
            #expect(finding.usual == day.expected.usual, "\(day.name)")
            #expect(finding.missing.map(\.rawValue) == day.expected.missing, "\(day.name)")
        }
    }

    @Test("Test The Question Rests As In The Shared Maths")
    func testRests() throws {
        for item in try fixture().rests {
            let answers = try item.input.map {
                ShortFoodDay.PastAnswer(daysAgo: $0.daysAgo, answer: try #require(ShortFoodDay.Answer(rawValue: $0.answer)))
            }
            #expect(ShortFoodDay.rests(after: answers) == item.expected, "\(item.name)")
        }
    }

    @Test("Test A Usual Meal Is The Same As In The Shared Maths")
    func testUsualMeal() throws {
        for item in try fixture().usualMeal {
            #expect(ShortFoodDay.usualMeal(item.input.map(\.target)) == item.expected?.target, "\(item.name)")
        }
    }
}
