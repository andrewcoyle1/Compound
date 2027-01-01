//
//  FeedbackInteractor.swift
//  Compound
//

@MainActor
protocol FeedbackInteractor: GlobalInteractor { }

extension CoreInteractor: FeedbackInteractor { }
