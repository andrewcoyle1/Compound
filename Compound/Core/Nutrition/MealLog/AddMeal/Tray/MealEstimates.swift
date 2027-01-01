//
//  MealEstimates.swift
//  Compound
//
//  What an AI makes of a meal, in a photo or in words, for the user to correct on the plate.
//

import SwiftUI

@MainActor
protocol MealEstimatesInteractor: GlobalInteractor {
    func analyzeFood(imageData: Data, note: String?) async throws -> String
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
    /// - Parameter newId: for a food that isn't in the library.
    func mealItem(newId: String) -> MealItemModel {
        var nutrients = NutrientMap()
        if let calories { nutrients[.calories] = calories }
        if let proteinGrams { nutrients[.protein] = proteinGrams }
        if let carbGrams { nutrients[.carbs] = carbGrams }
        if let fatGrams { nutrients[.fatTotal] = fatGrams }
        return MealItemModel(
            itemId: UUID().uuidString,
            sourceType: .ingredient,
            sourceId: ingredientId ?? newId,
            displayName: name,
            amount: amountGrams,
            unit: "g",
            resolvedGrams: amountGrams,
            resolvedMilliliters: nil,
            nutrients: nutrients,
            isEstimate: true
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
        case refused(AIRequestError)
        case failed
    }

    /// The longest description or note that is sent.
    static let longestDescription = 500

    private let interactor: MealEstimatesInteractor
    private(set) var state: State = .idle
    private var latest = 0

    init(interactor: MealEstimatesInteractor) {
        self.interactor = interactor
    }

    /// What is on the plate in a photo, or `nil` when there was no answer or another question took its place.
    func items(in photo: UIImage, note: String = "") async -> [MealItemModel]? {
        let note = Self.trimmed(note)
        return await ask { [interactor] in
            guard let data = await CameraCrop.jpeg(of: photo) else { throw CocoaError(.fileReadCorruptFile) }
            return try await interactor.analyzeFood(imageData: data, note: note.isEmpty ? nil : note)
        }
    }

    func items(describedAs words: String) async -> [MealItemModel]? {
        let words = Self.trimmed(words)
        guard !words.isEmpty else { return nil }
        return await ask { [interactor] in try await interactor.describeMeal(text: words) }
    }

    private static func trimmed(_ words: String) -> String {
        String(words.trimmingCharacters(in: .whitespacesAndNewlines).prefix(longestDescription))
    }

    func startOver() {
        latest += 1
        state = .idle
    }

    private func ask(_ question: @MainActor () async throws -> String) async -> [MealItemModel]? {
        latest += 1
        let asked = latest
        guard !interactor.isOffline else {
            state = .offline
            return nil
        }
        state = .asking
        do {
            let json = try await question()
            let found = try JSONDecoder().decode(FoodAnalysisResponse.self, from: Data(json.utf8)).items
            interactor.trackEvent(event: Event.success(count: found.count))
            guard asked == latest else { return nil }
            state = .found(found.count)
            // Named twice, it is one food.
            let ids = Dictionary(found.map { ($0.name.foodNameKey, UUID().uuidString) }, uniquingKeysWith: { first, _ in first })
            return found.map { $0.mealItem(newId: ids[$0.name.foodNameKey] ?? UUID().uuidString) }
        } catch {
            interactor.trackEvent(event: Event.fail(error: error))
            guard asked == latest else { return nil }
            if let refusal = error as? AIRequestError {
                state = .refused(refusal)
            } else {
                state = interactor.isOffline ? .offline : .failed
            }
            return nil
        }
    }
}

extension MealEstimates.State {
    /// Why there are no foods, or no new ones. `nil` when there is nothing to say.
    func problem(isPhoto: Bool) -> LocalizedStringKey? {
        switch self {
        case .idle, .asking: return nil
        case .found(let count):
            guard count == 0 else { return nil }
            return isPhoto
                ? "No foods recognized. Retake the photo in good light, or use Search or Describe."
                : "No foods recognized. Try naming each food and its amount."
        case .offline:
            return isPhoto
                ? "You're offline. Connect to the internet to analyze this photo."
                : "You're offline. Connect to the internet to estimate a meal."
        case .refused(.dailyLimit): return "You’ve used today’s AI estimates. Search for the foods, or try again tomorrow."
        case .refused(.tooManyAtOnce): return "That was a lot of estimates at once. Wait a minute and try again."
        case .refused(.tookTooLong): return "The estimate took too long. Try again."
        case .failed: return "Couldn't get an estimate right now. Try again, or add it another way below."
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
            // Nothing is broken: the server said no, or not yet.
            case .fail(let error): return error is AIRequestError ? .warning : .severe
            }
        }
    }
}
