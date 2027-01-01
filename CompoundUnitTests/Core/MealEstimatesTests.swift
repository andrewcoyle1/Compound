//
//  MealEstimatesTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
import UIKit
@testable import Compound

/// A meal photographed or described, as an AI makes it out. A model's output is often malformed or
/// surprising: a bad answer has to end the waiting and say so, and an item carries what the model said rather
/// than zeros for what it did not.
@MainActor
struct MealEstimatesTests {

    private final class Interactor: SpyGlobalInteractor, MealEstimatesInteractor {
        var json = ""
        var error: Error?
        private(set) var photos: [Int] = []
        private(set) var words: [String] = []
        private var gate: CheckedContinuation<Void, Never>?
        var holds = false

        func release() {
            gate?.resume()
            gate = nil
        }

        private(set) var sizes: [CGSize] = []
        func analyzeFood(imageData: Data, note: String?) async throws -> String {
            sizes.append(UIImage(data: imageData)?.size ?? .zero)
            photos.append(imageData.count)
            return try await answer()
        }

        func describeMeal(text: String) async throws -> String {
            words.append(text)
            return try await answer()
        }

        private func answer() async throws -> String {
            let json = json
            if holds {
                holds = false
                await withCheckedContinuation { gate = $0 }
            }
            if let error { throw error }
            return json
        }
    }

    private func json(_ fields: String = #""calories": 220, "proteinGrams": 14, "carbGrams": 2, "fatGrams": 17"#) -> String {
        #"{"items": [{"id": "1", "name": "Scrambled Eggs", "amountGrams": 150, \#(fields)}]}"#
    }

    @Test("Test A Photo Becomes Items With The Models Figures")
    func testAPhotoBecomesItems() async throws {
        let interactor = Interactor()
        interactor.json = json()
        let estimates = MealEstimates(interactor: interactor)
        let photo = UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1)).image { $0.fill(CGRect(x: 0, y: 0, width: 1, height: 1)) }

        let item = try #require(await estimates.items(in: photo)?.first)

        #expect((interactor.photos.first ?? 0) > 0)
        #expect(estimates.state == .found(1))
        #expect(item.displayName == "Scrambled Eggs")
        #expect(item.resolvedGrams == 150)
        // For the amount it estimated, not per 100 g.
        #expect(item.calories == 220)
        #expect(item.nutrients[.protein] == 14)
    }

    @Test("Test A Nutrient The Model Omitted Is Absent")
    func testAnOmittedNutrientIsAbsent() async throws {
        let interactor = Interactor()
        interactor.json = json(#""calories": 220, "ingredientId": "eggs""#)

        let item = try #require(await MealEstimates(interactor: interactor).items(describedAs: "eggs")?.first)

        #expect(item.nutrients[.protein] == nil)
        #expect(item.sourceId == "eggs")
    }

    @Test("Test Words Are Trimmed And Empty Ones Are Not Sent")
    func testWordsAreTrimmed() async {
        let interactor = Interactor()
        interactor.json = json()
        let estimates = MealEstimates(interactor: interactor)

        #expect(await estimates.items(describedAs: "  \n") == nil)
        #expect(estimates.state == .idle)
        _ = await estimates.items(describedAs: "  two eggs ")
        _ = await estimates.items(describedAs: String(repeating: "a", count: 900))

        #expect(interactor.words.first == "two eggs")
        #expect(interactor.words.last?.count == MealEstimates.longestDescription)
        #expect(interactor.words.count == 2)
    }

    @Test("Test An Unreadable Answer Or An Error Is Said And Reported")
    func testAFailureIsSaidAndReported() async {
        let interactor = Interactor()
        interactor.json = "I could not see the plate clearly."
        let estimates = MealEstimates(interactor: interactor)

        #expect(await estimates.items(describedAs: "eggs") == nil)
        #expect(estimates.state == .failed)
        #expect(interactor.trackedEventNames == ["MealEstimate_Analyse_Fail"])

        // The next one starts clean.
        interactor.json = json()
        _ = await estimates.items(describedAs: "eggs")
        #expect(estimates.state == .found(1))
    }

    @Test("Test Offline Nothing Is Sent")
    func testOfflineNothingIsSent() async {
        let interactor = Interactor()
        interactor.isOffline = true
        let estimates = MealEstimates(interactor: interactor)

        #expect(await estimates.items(describedAs: "eggs") == nil)
        #expect(estimates.state == .offline)
        #expect(interactor.words.isEmpty)
    }

    /// Starting over forgets the answer on its way: it is to words that are no longer there.
    @Test("Test An Answer After Starting Over Is Dropped")
    func testALateAnswerIsDropped() async {
        let interactor = Interactor()
        interactor.json = json()
        interactor.holds = true
        let estimates = MealEstimates(interactor: interactor)
        let asked = Task { await estimates.items(describedAs: "eggs") }
        await TestManagers.eventually { interactor.words.count == 1 && estimates.state == .asking }

        estimates.startOver()
        interactor.release()

        #expect(await asked.value == nil)
        #expect(estimates.state == .idle)
    }

    @Test("Test The Servers Refusals Are Told Apart, And Aren't Faults", arguments: [
        AIRequestError.dailyLimit, .tooManyAtOnce, .tookTooLong
    ])
    func testRefusals(refusal: AIRequestError) async {
        let interactor = Interactor()
        interactor.error = refusal
        let estimates = MealEstimates(interactor: interactor)
        #expect(await estimates.items(describedAs: "eggs") == nil)
        #expect(estimates.state == .refused(refusal))
        #expect(estimates.state.problem(isPhoto: true) != MealEstimates.State.failed.problem(isPhoto: true))
        #expect(MealEstimates.Event.fail(error: refusal).type == .warning)
        #expect(MealEstimates.Event.fail(error: URLError(.unknown)).type == .severe)
    }

    /// The server takes 10 MB, which a photo from the library can pass.
    @Test("Test A Large Photo Is Made Smaller")
    func testALargePhotoIsMadeSmaller() async {
        let interactor = Interactor()
        interactor.json = json()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let size = CGSize(width: 4_096, height: 1_024)
        let photo = UIGraphicsImageRenderer(size: size, format: format).image { $0.fill(CGRect(origin: .zero, size: size)) }
        _ = await MealEstimates(interactor: interactor).items(in: photo)
        #expect(interactor.sizes == [CGSize(width: 2_048, height: 512)])
    }
}
