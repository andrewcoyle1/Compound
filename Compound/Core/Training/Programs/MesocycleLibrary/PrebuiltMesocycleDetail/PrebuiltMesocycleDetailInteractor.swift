//
//  PrebuiltMesocycleDetailInteractor.swift
//  Compound
//
//  Created by Andrew Coyle on 25/09/2026.
//

@MainActor
protocol PrebuiltMesocycleDetailInteractor: GlobalInteractor {
    var userId: String? { get }
    func keepCopy(of prebuilt: Mesocycle) async throws -> Mesocycle
    func startPrebuiltMesocycle(_ mesocycle: Mesocycle) async throws -> Mesocycle
}

extension CoreInteractor: PrebuiltMesocycleDetailInteractor { }
