//
//  AddMealRouter.swift
//  Compound
//
//  Created by Andrew Coyle on 27/11/2025.
//

import SwiftUI

@MainActor
protocol AddMealRouter: GlobalRouter {
    func showNutritionLibraryPickerView(delegate: NutritionLibraryPickerDelegate)
    func showCreateFoodView(delegate: CreateFoodDelegate)
    /// To pick a food for something else: what a photo got wrong or missed.
    func showAddMealView(delegate: AddMealDelegate)
    /// Before the first photo: where it goes, and whether to take one or choose one.
    func showPhotoDisclosure(onTake: @escaping @Sendable () -> Void, onChoose: @escaping @Sendable () -> Void)
    /// Logging a plate that an estimate's foods aren't on.
    func showGuessesNotAdded(count: Int, onAdd: @escaping @Sendable () -> Void, onWithout: @escaping @Sendable () -> Void)
    /// Closing the logger on them.
    func showGuessesLeftBehind(count: Int, onAdd: @escaping @Sendable () -> Void, onWithout: @escaping @Sendable () -> Void)
}

extension CoreRouter: AddMealRouter {
    func showGuessesNotAdded(count: Int, onAdd: @escaping @Sendable () -> Void, onWithout: @escaping @Sendable () -> Void) {
        showAlert(
            title: String(localized: "\(count) foods not added yet"),
            subtitle: String(localized: "An AI estimated them, and they aren’t in this meal."),
            buttons: {
                AnyView(VStack {
                    Button("Add and Log", action: onAdd)
                    Button("Log Without Them", action: onWithout)
                    Button("Keep Editing", role: .cancel) { }
                })
            }
        )
    }

    func showGuessesLeftBehind(count: Int, onAdd: @escaping @Sendable () -> Void, onWithout: @escaping @Sendable () -> Void) {
        showAlert(
            title: String(localized: "\(count) foods not added yet"),
            subtitle: String(localized: "Added, they’re kept with this meal until you log it."),
            buttons: {
                AnyView(VStack {
                    Button("Add and Close", action: onAdd)
                    Button("Leave Without Them", role: .destructive, action: onWithout)
                    Button("Keep Editing", role: .cancel) { }
                })
            }
        )
    }

    func showPhotoDisclosure(onTake: @escaping @Sendable () -> Void, onChoose: @escaping @Sendable () -> Void) {
        showAlert(
            title: String(localized: "Photograph a Meal"),
            subtitle: String(localized: "Estimated by AI from your photo. The photo is sent to Google's AI service for analysis and isn't stored by Compound. With no signal, it waits on this phone."),
            buttons: {
                AnyView(VStack {
                    Button("Take Photo", action: onTake)
                    Button("Choose from Library", action: onChoose)
                    Button("Cancel", role: .cancel) { }
                })
            }
        )
    }
}
