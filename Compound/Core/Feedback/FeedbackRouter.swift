//
//  FeedbackRouter.swift
//  Compound
//

@MainActor
protocol FeedbackRouter: ShareSheetRouter { }

extension CoreRouter: FeedbackRouter { }
