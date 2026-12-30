//
//  MealDetailRouter.swift
//  Compound
//
//  Created by Andrew Coyle on 27/11/2025.
//

import SwiftUI

@MainActor
protocol MealDetailRouter: GlobalRouter {
    func showAddMealView(delegate: AddMealDelegate)
#if !targetEnvironment(macCatalyst)
    func showBarcodeScannerView(delegate: BarcodeScannerDelegate)
#endif
    /// Leaving with changes that aren't saved.
    func showUnsavedChanges(count: Int, onSave: @escaping @Sendable () -> Void, onDiscard: @escaping @Sendable () -> Void)
}

extension CoreRouter: MealDetailRouter {
    func showUnsavedChanges(count: Int, onSave: @escaping @Sendable () -> Void, onDiscard: @escaping @Sendable () -> Void) {
        showAlert(
            title: String(localized: "Save \(count) changes?"),
            subtitle: String(localized: "This meal stays as it was until you save."),
            buttons: {
                AnyView(VStack {
                    Button("Save", action: onSave)
                    Button("Don’t Save", role: .destructive, action: onDiscard)
                    Button("Keep Editing", role: .cancel) { }
                })
            }
        )
    }
}
