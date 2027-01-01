//
//  SearchResults.swift
//  Compound
//
//  What the search fields share. There is no Search tab: each library has a field of its own, and they
//  match the same way.
//

import Foundation

protocol SearchListItem: Identifiable {
    var id: String { get }
    var name: String { get }
    var description: String? { get }
    var imageURL: String? { get }
}

/// What a search of each looks through, the most telling first (see `FuzzySearch`).

extension ExerciseModel {
    /// Muscles too: "quads" finds a squat, though the word is in neither its name nor its description.
    var searchFields: [[String]] {
        [[name], alternateNames, muscleGroups.keys.map(\.name), [description ?? ""]]
    }
}

extension FoodModel {
    var searchFields: [[String]] { [[name], [brandName ?? ""], [description ?? ""]] }
}

extension RecipeTemplateModel {
    /// Also found by what is in it.
    var searchFields: [[String]] { [[name], ingredients.map(\.name), [description ?? ""]] }
}
