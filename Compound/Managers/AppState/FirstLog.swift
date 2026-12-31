//
//  FirstLog.swift
//  Compound
//

import Foundation

/// What was picked on the first screen. Today opens it once, and forgets it.
enum FirstLog: String, CaseIterable, Sendable {
    case workout, meal, weight, look
}

extension CoreInteractor {

    func setFirstLog(_ log: FirstLog) {
        appState.firstLog = log
    }

    func takeFirstLog() -> FirstLog? {
        defer { appState.firstLog = nil }
        return appState.firstLog
    }
}
