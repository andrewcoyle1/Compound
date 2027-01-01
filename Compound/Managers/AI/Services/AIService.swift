//
//  AIService.swift
//  Compound
//
//  Created by Andrew Coyle on 10/15/24.
//
import SwiftUI

/// Why the server didn't answer, where there is something to say about it.
enum AIRequestError: Error, Equatable {
    /// As many as one person may ask for in a day.
    case dailyLimit
    case tooManyAtOnce
    case tookTooLong
}

protocol AIService: Sendable {
    func generateImage(input: String) async throws -> UIImage
    /// - Parameter note: what the photo can't show, such as the oil it was cooked in.
    func analyzeFood(imageData: Data, note: String?) async throws -> String
    func analyzeNutritionLabel(text: String) async throws -> String
    func describeMeal(text: String) async throws -> String
}
