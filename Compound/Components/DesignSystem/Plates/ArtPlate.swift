//
//  ArtPlate.swift
//  Compound
//

import SwiftUI

/// A plate with an exercise's drawing over its name and figure: a workout in a plan, an exercise in a
/// workout, a choice to swap to. Two across.
struct ArtPlate: View {
    let title: String
    var figure: String?
    var unit: String?
    var detail: String?
    let imageName: String?
    /// What an exercise works, drawn when there is no picture of it.
    var focus: MuscleFocus?
    var surface: PlateSurface = .surface
    /// Its place in the order, while that is being changed.
    var place: Int?
    /// Marks something to know before picking it. `detail` says what.
    var isWarned = false

    private static let art: CGFloat = 76

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            HStack(alignment: .top) {
                art
                Spacer(minLength: 0)
                if let place {
                    Text(verbatim: place.formatted()).plateFont(.figureSmall).foregroundStyle(surface.softInk)
                } else if isWarned {
                    Image(systemName: Symbol.warning)
                        .plateFont(.noteStrong)
                        .foregroundStyle(.onMetric)
                        .frame(width: PlateMetrics.check, height: PlateMetrics.check)
                        .background(Color.warning, in: .circle)
                        .accessibilityHidden(true)
                }
            }
            Spacer(minLength: Spacing.xs)
            Text(verbatim: title).plateFont(.plateTitle).lineLimit(3).minimumScaleFactor(0.85)
            if let figure { Figure(figure, unit: unit, font: .figureSmall, unitColor: surface.softInk) }
            if let detail {
                Text(verbatim: detail).plateFont(.note).foregroundStyle(surface.softInk).lineLimit(2)
            }
        }
        .multilineTextAlignment(.leading)
        .padding(PlateMetrics.padding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .plateSurface(surface)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var art: some View {
        if surface == .picked, imageName?.isEmpty == false || focus?.isDrawn == true {
            // The drawing is black and gray, so it keeps a light plate on black.
            ExerciseArt(imageName: imageName, focus: focus)
                .padding(Spacing.xs)
                .frame(width: Self.art, height: Self.art)
                .background(Color.surface, in: .rect(cornerRadius: PlateMetrics.keyRadius, style: .continuous))
        } else {
            ExerciseArtSpace(imageName: imageName, focus: focus, ink: surface.softInk).frame(width: Self.art, height: Self.art)
        }
    }
}

#Preview {
    PlateGrid {
        ArtPlate(title: "Pull Day A", figure: "15", unit: "sets, ~40 min", imageName: ExerciseModel.mock.imageURL)
        ArtPlate(title: "T-Bar Row", figure: "4 × 8–12", detail: "was 3 × 8–12", imageName: ExerciseModel.mock.imageURL, surface: .picked, place: 2)
        ArtPlate(title: "My Row", imageName: nil, focus: MuscleFocus([.lats: .primary, .biceps: .secondary]))
        ArtPlate(title: "My Row", imageName: nil, focus: MuscleFocus([.lats: .primary, .biceps: .secondary]), surface: .picked)
    }
    .padding()
    .background(Color.canvas)
}
