//
//  CreateExerciseRouter.swift
//  Compound
//
//  Created by Andrew Coyle on 28/11/2025.
//

@MainActor
protocol CreateExerciseRouter: GlobalRouter {
    func showEquipmentPickerView(delegate: EquipmentPickerDelegate)
    func dismissScreen()
}

extension CoreRouter: CreateExerciseRouter { }
