//
//  BodyFigure.swift
//  Compound
//

import SwiftUI

/// Whose body the exercise pictures and the muscle map draw: the reader's own, on every screen. Someone
/// else's workout is drawn with it too, so that a picture never says what sex another person gave.
enum BodyFigure: CaseIterable, Sendable {
    case man, woman

    /// The man, unless they said female.
    init(_ gender: Gender?) {
        self = gender == .female ? .woman : .man
    }

    /// The name of an exercise's picture with this figure in it. It is the name as given when the app
    /// ships no such picture: equipment, a photo of the user's own, or an exercise not drawn yet.
    ///
    /// Only what is shown takes it. What is stored keeps the plain name, which the other apps know.
    func picture(_ name: String) -> String {
        guard self == .woman, !name.isEmpty, !name.contains("/") else { return name }
        let own = name + Self.womanSuffix
        return UIImage(named: own) == nil ? name : own
    }

    static let womanSuffix = "-woman"
}

extension EnvironmentValues {
    /// Set once, in `AppView`, from the profile.
    @Entry var bodyFigure = BodyFigure.man
}
