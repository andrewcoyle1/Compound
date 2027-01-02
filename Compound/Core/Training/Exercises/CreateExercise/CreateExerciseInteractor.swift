//
//  CreateExerciseInteractor.swift
//  Compound
//
//  Created by Andrew Coyle on 28/11/2025.
//

import SwiftUI

@MainActor
protocol CreateExerciseInteractor: GlobalInteractor {
    var currentUser: UserModel? { get }
    var allEquipmentTypes: [AnyEquipment] { get }
    func saveExerciseModel(exercise: ExerciseModel, image: PlatformImage?) async throws
    func updateOwnExercises(_ exercises: [ExerciseModel]) async throws
}

extension CoreInteractor: CreateExerciseInteractor { }
