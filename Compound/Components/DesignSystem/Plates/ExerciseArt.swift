//
//  ExerciseArt.swift
//  Compound
//

import SwiftUI

/// An exercise's drawing, cut out, straight on a plate or a stage. It is art: nothing to tap, and
/// VoiceOver skips it, so its exercise is always named beside it.
///
/// Its barbells and plates are black, which dark mode's cards swallow. `darkRim` is the one place that
/// deals with it: a thin light edge round the drawing, in dark only.
struct ExerciseArt: View {
    let imageName: String?

    @Environment(\.colorScheme) private var colorScheme

    /// How strong the edge is in dark, 0 to 1, and how thick. 0 takes it away.
    static let darkRim = 0.5
    static let darkRimWidth: CGFloat = 0.8

    var body: some View {
        if let imageName, !imageName.isEmpty {
            let rim = Color.white.opacity(colorScheme == .dark ? Self.darkRim : 0)
            ImageLoaderView(urlString: imageName, resizingMode: .fit, clipShape: AnyShape(Rectangle()))
                .shadow(color: rim, radius: Self.darkRimWidth)
                .shadow(color: rim, radius: Self.darkRimWidth)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

/// The same on a tile, where an exercise with no drawing keeps the room for one, so that a row stays level.
struct ExerciseArtSpace: View {
    let imageName: String?
    /// What it works, drawn when there is no picture of it.
    var focus: MuscleFocus?
    /// What the stand-in is drawn in, for a plate that isn't white.
    var ink: Color = .inkSecondary

    var body: some View {
        ZStack {
            Color.clear
            if imageName?.isEmpty ?? true, let focus, focus.frame != nil {
                MuscleCloseUp(focus: focus)
            } else if imageName?.isEmpty ?? true {
                Image(systemName: Symbol.equipment)
                    .plateFont(.title)
                    .foregroundStyle(ink)
                    .accessibilityHidden(true)
            } else {
                ExerciseArt(imageName: imageName)
            }
        }
    }
}
