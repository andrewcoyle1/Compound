//
//  MealEstimates.swift
//  Compound
//
//  What an AI makes of a meal, in a photo or in words, for the user to correct on the plate.
//

import SwiftUI

@MainActor
protocol MealEstimatesInteractor: GlobalInteractor {
    func analyzeFood(imageData: Data) async throws -> String
    func describeMeal(text: String) async throws -> String
}

private struct FoodAnalysisResponse: Decodable {
    let items: [FoodAnalysisItem]
}

struct FoodAnalysisItem: Identifiable, Decodable {
    let id: String
    let name: String
    let amountGrams: Double
    let calories: Double?
    let proteinGrams: Double?
    let carbGrams: Double?
    let fatGrams: Double?
    let ingredientId: String?

    /// The estimate as a meal item, as is. The model's figures are absolute for the amount it
    /// estimated, so they go through unscaled; a nutrient it did not give stays absent.
    var mealItem: MealItemModel {
        var nutrients = NutrientMap()
        if let calories { nutrients[.calories] = calories }
        if let proteinGrams { nutrients[.protein] = proteinGrams }
        if let carbGrams { nutrients[.carbs] = carbGrams }
        if let fatGrams { nutrients[.fatTotal] = fatGrams }
        return MealItemModel(
            itemId: UUID().uuidString,
            sourceType: .ingredient,
            sourceId: ingredientId ?? UUID().uuidString,
            displayName: name,
            amount: amountGrams,
            unit: "g",
            resolvedGrams: amountGrams,
            resolvedMilliliters: nil,
            nutrients: nutrients
        )
    }
}

/// One question to the AI at a time. Asking again, or starting over, forgets an answer still on its way.
@Observable
@MainActor
final class MealEstimates {

    enum State: Equatable {
        case idle
        case asking
        case found(Int)
        case offline
        case failed
    }

    /// The longest description that is sent.
    static let longestDescription = 500

    private let interactor: MealEstimatesInteractor
    private(set) var state: State = .idle
    private var latest = 0

    init(interactor: MealEstimatesInteractor) {
        self.interactor = interactor
    }

    /// What is on the plate in a photo, or nothing when it can't be told or another photo took its place.
    func items(in photo: UIImage) async -> [MealItemModel] {
        await ask { [interactor] in
            guard let data = photo.jpegData(compressionQuality: 0.8) else { throw CocoaError(.fileReadCorruptFile) }
            return try await interactor.analyzeFood(imageData: data)
        }
    }

    func items(describedAs words: String) async -> [MealItemModel] {
        let words = String(words.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.longestDescription))
        guard !words.isEmpty else { return [] }
        return await ask { [interactor] in try await interactor.describeMeal(text: words) }
    }

    func startOver() {
        latest += 1
        state = .idle
    }

    private func ask(_ question: @MainActor () async throws -> String) async -> [MealItemModel] {
        latest += 1
        let asked = latest
        guard !interactor.isOffline else {
            state = .offline
            return []
        }
        state = .asking
        do {
            let json = try await question()
            let found = try JSONDecoder().decode(FoodAnalysisResponse.self, from: Data(json.utf8)).items
            interactor.trackEvent(event: Event.success(count: found.count))
            guard asked == latest else { return [] }
            state = .found(found.count)
            return found.map(\.mealItem)
        } catch {
            interactor.trackEvent(event: Event.fail(error: error))
            if asked == latest { state = interactor.isOffline ? .offline : .failed }
            return []
        }
    }
}

extension MealEstimates {
    enum Event: LoggableEvent {
        case success(count: Int)
        case fail(error: Error)

        var eventName: String {
            switch self {
            case .success: return "MealEstimate_Analyse_Success"
            case .fail: return "MealEstimate_Analyse_Fail"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .success(let count): return ["item_count": count]
            case .fail(let error): return error.eventParameters
            }
        }

        var type: LogType {
            switch self {
            case .success: return .analytic
            case .fail: return .severe
            }
        }
    }
}
