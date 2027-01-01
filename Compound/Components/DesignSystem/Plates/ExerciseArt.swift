//
//  ExerciseArt.swift
//  Compound
//

import SwiftUI

/// An exercise's drawing, cut out, straight on a plate or a stage, or its muscles close up when it has no
/// picture. With neither it takes no room. It is art: nothing to tap, and
/// VoiceOver skips it, so its exercise is always named beside it.
///
/// The library's pictures come in light and dark. Equipment's come in one, with black plates that dark
/// mode's cards swallow, so `isRimmed` puts a thin light edge round those, in dark only.
struct ExerciseArt: View {
    let imageName: String?
    /// What it works, drawn when there is no picture of it.
    var focus: MuscleFocus?
    var isRimmed = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.bodyFigure) private var bodyFigure

    /// How strong the edge is in dark, 0 to 1, and how thick. 0 takes it away.
    static let darkRim = 0.5
    static let darkRimWidth: CGFloat = 0.8

    var body: some View {
        if let imageName, !imageName.isEmpty {
            let rim = Color.white.opacity(isRimmed && colorScheme == .dark ? Self.darkRim : 0)
            ImageLoaderView(urlString: bodyFigure.picture(imageName), resizingMode: .fit, clipShape: AnyShape(Rectangle()))
                .shadow(color: rim, radius: Self.darkRimWidth)
                .shadow(color: rim, radius: Self.darkRimWidth)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        } else if let focus, focus.isDrawn {
            MuscleCloseUp(focus: focus)
        }
    }
}

/// The same on a tile, where one with neither a picture nor muscles keeps the room, so that a row stays level.
struct ExerciseArtSpace: View {
    let imageName: String?
    /// What it works, drawn when there is no picture of it.
    var focus: MuscleFocus?
    /// What the stand-in is drawn in, for a plate that isn't white.
    var ink: Color = .inkSecondary

    var body: some View {
        ZStack {
            Color.clear
            if imageName?.isEmpty ?? true, focus?.isDrawn != true {
                Image(systemName: Symbol.equipment)
                    .plateFont(.title)
                    .foregroundStyle(ink)
                    .accessibilityHidden(true)
            } else {
                ExerciseArt(imageName: imageName, focus: focus)
            }
        }
    }
}
