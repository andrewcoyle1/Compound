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
    /// The camera is off, or there is none. Without `onOpenSettings` there is nothing to turn on.
    func showNoCamera(onChoose: @escaping @Sendable () -> Void, onOpenSettings: (@Sendable () -> Void)?)
}

extension CoreRouter: AddMealRouter {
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

    func showNoCamera(onChoose: @escaping @Sendable () -> Void, onOpenSettings: (@Sendable () -> Void)?) {
        showAlert(
            title: onOpenSettings == nil ? String(localized: "Camera Unavailable") : String(localized: "Camera Access Is Off"),
            subtitle: onOpenSettings == nil
                ? String(localized: "This device has no camera. You can still add foods with Search or Describe.")
                : String(localized: "Allow camera access in Settings to photograph a meal. You can still add foods with Search or Describe."),
            buttons: {
                AnyView(VStack {
                    Button("Choose from Library", action: onChoose)
                    if let onOpenSettings { Button("Open Settings", action: onOpenSettings) }
                    Button("Cancel", role: .cancel) { }
                })
            }
        )
    }
}
