//
//  WorkoutInteractor.swift
//  Compound
//
//  Created by Cursor on 07/02/2026.
//

import SwiftUI

@MainActor
protocol WorkoutInteractor: GlobalInteractor {
    var currentUser: UserModel? { get }
    var workoutSessions: [WorkoutSessionModel] { get }
    var activeMesocycle: Mesocycle? { get }
    /// A block that is done and waits for what comes next: it has no round under way.
    var endedBlock: EndedBlock? { get }
}

extension CoreInteractor: WorkoutInteractor { }
