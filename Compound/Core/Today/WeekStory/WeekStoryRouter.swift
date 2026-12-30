//
//  WeekStoryRouter.swift
//  Compound
//

import SwiftUI

@MainActor
protocol WeekStoryRouter: ShareSheetRouter, AskCoachRouter { }

extension CoreRouter: WeekStoryRouter { }
