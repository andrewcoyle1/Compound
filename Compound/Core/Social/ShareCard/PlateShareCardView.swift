//
//  PlateShareCardView.swift
//  Compound
//
//  A plate just earned, as a 4:5 picture, 1080 by 1350 pixels. It looks the same in light and in dark.
//

import SwiftUI

struct PlateShareCardView: View {

    nonisolated static let size = CGSize(width: 360, height: 450)

    let plate: ProfilePlate

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            ZStack {
                Rectangle().fill(Color.inkQuaternary).frame(height: 12)
                MilestonePlate(milestone: plate.milestone, size: 232)
                    .background(Circle().fill(Color.surface).padding(-6))
            }
            Spacer()
            VStack(spacing: 4) {
                Text(verbatim: plate.milestone.title)
                    .font(.system(size: 30, weight: .heavy))
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                if let day = plate.day {
                    Text(verbatim: day.formatted(.dateTime.year().month(.wide).day()))
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color.inkSecondary)
                }
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 24)
            Spacer()
            CardWordmark().padding(.bottom, 22)
        }
        .foregroundStyle(Color.inkPrimary)
        .frame(width: Self.size.width, height: Self.size.height)
        .background(Color.surface)
        .clipped()
        .environment(\.colorScheme, .light)
        .dynamicTypeSize(.large)
    }

    @MainActor
    static func render(_ plate: ProfilePlate) -> UIImage? {
        let renderer = ImageRenderer(content: PlateShareCardView(plate: plate))
        renderer.scale = ShareCardRenderer.scale
        renderer.proposedSize = ProposedViewSize(size)
        renderer.isOpaque = true
        return renderer.uiImage
    }
}

#Preview {
    VStack {
        PlateShareCardView(plate: ProfilePlate(milestone: Milestone(kind: .workouts, count: 100, isEarned: true), day: .now, workoutName: "Leg Day"))
        PlateShareCardView(plate: ProfilePlate(milestone: Milestone(kind: .weeks, count: 10, isEarned: true), day: .now, workoutName: "Leg Day"))
    }
}
