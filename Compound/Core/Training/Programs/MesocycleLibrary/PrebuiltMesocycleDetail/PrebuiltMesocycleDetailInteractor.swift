//
//  PrebuiltMesocycleDetailInteractor.swift
//  Compound
//
//  Created by Andrew Coyle on 25/09/2026.
//

@MainActor
protocol PrebuiltMesocycleDetailInteractor: GlobalInteractor {
    var userId: String? { get }
    func startPrebuiltMesocycle(_ mesocycle: Mesocycle) async throws -> Mesocycle
}

extension CoreInteractor: PrebuiltMesocycleDetailInteractor { }
