//
//  TrainingPlanAccess.swift
//  Compound
//

/// The one switch for the saved training plan (docs/specs/training-plan-saved.md). While it is off nothing listens to the
/// plan's collections or writes to them. It stays off until the server's rules are released, a physiotherapist or sports
/// doctor has read the table of pain and illness, and the owner says so.
enum TrainingPlanAccess {
    static let isReleased = false
}
