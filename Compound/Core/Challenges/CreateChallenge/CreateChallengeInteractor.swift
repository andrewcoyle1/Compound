//
//  CreateChallengeInteractor.swift
//  Compound
//

@MainActor
protocol CreateChallengeInteractor: GlobalInteractor {
    var currentUser: UserModel? { get }
    var followingUsers: [UserModel] { get }
    @discardableResult
    func createChallenge(_ plan: ChallengePlan) async throws -> ChallengeModel
}

extension CoreInteractor: CreateChallengeInteractor { }
