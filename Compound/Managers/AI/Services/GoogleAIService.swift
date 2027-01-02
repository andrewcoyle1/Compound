//
//  GoogleAIService.swift
//  Compound
//
//  Created by Andrew Coyle on 28/09/2025.
//

import SwiftUI
import FirebaseFunctions
import FirebaseAuth
import FirebaseAppCheck

struct GoogleAIService: AIService {
    private let functions: Functions
    
    init(functions: Functions = Functions.functions(region: "us-central1")) {
        self.functions = functions
    }
    
    func generateImage(input: String) async throws -> UIImage {
        let payload: [String: Any] = [
            "prompt": input
        ]
        let callable = functions.httpsCallable("imageGenerate")
        let result = try await callable.call(payload)
        guard let dict = result.data as? [String: Any],
              let base64 = dict["base64"] as? String,
              let data = Data(base64Encoded: base64),
              let image = UIImage(data: data) else {
            throw GoogleAIError.invalidResponse
        }
        return image
    }
    
    func analyzeNutritionLabel(text: String) async throws -> String {
        let payload: [String: Any] = ["labelText": text]
        let result = try await functions.httpsCallable("nutritionLabelAnalyze").call(payload)
        guard let dict = result.data as? [String: Any],
              let json = dict["result"] as? String else {
            throw GoogleAIError.invalidResponse
        }
        return json
    }

    func analyzeFood(imageData: Data, note: String?) async throws -> String {
        try await foods("foodAnalyze", ["imageBase64": imageData.base64EncodedString(), "note": note])
    }

    func describeMeal(text: String) async throws -> String {
        try await foods("mealDescribe", ["description": text])
    }

    /// The foods come back named in the app's language, and none is put in the library: the meal logger does
    /// that for the ones that are logged.
    private func foods(_ function: String, _ input: [String: String?]) async throws -> String {
        var payload: [String: Any] = input.compactMapValues { $0 }
        payload["savesFoods"] = false
        payload["language"] = Bundle.main.preferredLocalizations.first.flatMap { Locale(identifier: $0).language.languageCode?.identifier }
        let result: HTTPSCallableResult
        do {
            result = try await functions.httpsCallable(function).call(payload)
        } catch {
            throw Self.requestError(error) ?? error
        }
        guard let dict = result.data as? [String: Any],
              let json = dict["result"] as? String else {
            throw GoogleAIError.invalidResponse
        }
        return json
    }

    /// The function's refusals carry a `reason` in their details (`countAiCall` in `functions/index.js`).
    static func requestError(_ error: Error) -> AIRequestError? {
        let error = error as NSError
        guard error.domain == FunctionsErrorDomain else { return nil }
        let reason = (error.userInfo[FunctionsErrorDetailsKey] as? [String: Any])?["reason"] as? String
        switch FunctionsErrorCode(rawValue: error.code) {
        case .resourceExhausted: return reason == "burst" ? .tooManyAtOnce : .dailyLimit
        case .deadlineExceeded: return .tookTooLong
        default: return nil
        }
    }

    enum GoogleAIError: LocalizedError {
        case invalidResponse
    }
}
