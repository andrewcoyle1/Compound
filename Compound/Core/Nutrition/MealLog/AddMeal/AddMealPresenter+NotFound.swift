//
//  AddMealPresenter+NotFound.swift
//  Compound
//

import Foundation

/// What to do with a food the search doesn't have.
extension AddMealPresenter {
    /// What was searched for is most likely its name. Saved, it goes on the plate.
    func onCreateFoodPressed() {
        router.showCreateFoodView(delegate: CreateFoodDelegate(name: search.query, onSaved: { [weak self] food in
            self?.bring([food.quickAddItem(lastLoggedIn: [])])
            self?.search.text = ""
            self?.searchEnds += 1
        }))
    }

    func onJustCaloriesPressed() {
        onPickerPressed(.quickAdd)
    }
}
