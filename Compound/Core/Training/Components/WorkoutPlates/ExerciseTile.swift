//
//  ExerciseTile.swift
//  Compound
//

import SwiftUI

/// An exercise in a library or a picker, three across.
struct ExerciseTile: View {
    let name: String
    let imageName: String?
    var focus: MuscleFocus?
    var figure: String?
    /// Ringed, with a check.
    var isPicked = false
    let action: () -> Void

    private static let art: CGFloat = 72

    static func columns(_ size: DynamicTypeSize) -> [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: PlateMetrics.gap, alignment: .top), count: size.isAccessibilitySize ? 1 : 3)
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                ExerciseArtSpace(imageName: imageName, focus: focus).frame(maxWidth: .infinity).frame(height: Self.art)
                Text(verbatim: name)
                    .plateFont(.noteStrong)
                    .lineLimit(2, reservesSpace: true)
                    .minimumScaleFactor(0.8)
                    .multilineTextAlignment(.leading)
                // Kept for one with no figure too, so that a row stays level.
                Text(verbatim: figure ?? " ").plateFont(.figureMini).accessibilityHidden(figure == nil)
            }
            .padding(Spacing.m)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .plateSurface(isRinged: isPicked)
            .overlay(alignment: .topTrailing) {
                if isPicked {
                    Image(systemName: Symbol.selected)
                        .plateFont(.noteStrong)
                        .foregroundStyle(.onAccent)
                        .frame(width: PlateMetrics.check, height: PlateMetrics.check)
                        .background(.tint, in: .circle)
                        .padding(Spacing.s)
                        .accessibilityHidden(true)
                }
            }
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// A search or a filter that leaves nothing, and what to do about it.
struct NoExercisesFound: View {
    /// Nil when no filter is on.
    let onClear: (() -> Void)?
    let onNew: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Text("No Matching Exercises").plateFont(.title).accessibilityAddTraits(.isHeader)
            Text("Try another word, or make it yourself.").plateFont(.detail).foregroundStyle(.inkSecondary)
            AdaptiveStack(spacing: Spacing.s) {
                if let onClear { Button("Clear Filters", action: onClear).buttonStyle(.plateQuiet) }
                Button("New Exercise", action: onNew).buttonStyle(.plateQuiet)
            }
        }
        .padding(Spacing.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface()
    }
}
