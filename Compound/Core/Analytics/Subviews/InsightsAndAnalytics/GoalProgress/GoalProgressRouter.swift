//
//  GoalProgressRouter.swift
//  Compound
//

import SwiftUI

@MainActor
protocol GoalProgressRouter: ScaleWeightRouter, YourPlanEntryRouter { }

extension CoreRouter: GoalProgressRouter { }
