//
//  AddMealPresenter+NotFound.swift
//  Compound
//

import Foundation

/// What to do with a food the search doesn't have.
extension AddMealPresenter {
    /// What was searched for is most likely its name. Saved, it goes on the plate.
    func onCreateFoodPressed() {
        var delegate = CreateFoodDelegate(name: search.query, onSaved: { [weak self] food in
            self?.bring([food.quickAddItem(lastLoggedIn: [])])
            self?.search.text = ""
        })
        // Once the sheet has gone, because the field takes the keyboard back as it goes. Closed without saving,
        // the search is still there to go on with.
        delegate.onDidDismiss = { [weak self] in
            guard let self, search.text.isEmpty else { return }
            searchEnds += 1
        }
        router.showCreateFoodView(delegate: delegate)
    }

    func onJustCaloriesPressed() {
        onPickerPressed(.quickAdd)
    }
}
