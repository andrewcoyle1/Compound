//
//  KeptPhotoPlate.swift
//  Compound
//

import SwiftUI

/// A meal's photo that waits for a signal, on the day it was taken. Tapping it reads it.
struct KeptPhotoPlate: View {
    let photo: KeptMealPhoto
    let isOffline: Bool
    let onOpen: () -> Void
    let onDelete: () -> Void

    @State private var image: UIImage?

    var body: some View {
        HStack(spacing: Spacing.s) {
            Button(action: onOpen) {
                HStack(spacing: Spacing.m) {
                    picture
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Photo from \(photo.date, format: .dateTime.hour().minute())").plateFont(.plateTitle)
                        Text(isOffline ? "Waiting for a signal" : "Ready to read")
                            .plateFont(.note)
                            .foregroundStyle(.inkSecondary)
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(.rect)
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(.plain)
            Button("Delete Photo", systemImage: Symbol.delete, action: onDelete).buttonStyle(.plateRoundOnCanvas)
        }
        .padding(Spacing.s)
        .plateSurface()
        .task(id: photo.url) { image = photo.image?.preparingThumbnail(of: CGSize(width: 180, height: 180)) }
    }

    private var picture: some View {
        Color.clear
            .frame(width: StripTile.height, height: StripTile.height)
            .overlay {
                if let image { Image(uiImage: image).resizable().scaledToFill() }
            }
            .background(Color.canvas)
            .clipShape(.rect(cornerRadius: PlateMetrics.keyRadius, style: .continuous))
            .accessibilityHidden(true)
    }
}

#Preview {
    VStack {
        KeptPhotoPlate(photo: KeptMealPhoto(mealId: "a", date: .now, url: URL(filePath: "/none.jpg")), isOffline: true) { } onDelete: { }
        KeptPhotoPlate(photo: KeptMealPhoto(mealId: "b", date: .now, url: URL(filePath: "/none.jpg")), isOffline: false) { } onDelete: { }
    }
    .padding(Spacing.l)
    .background(Color.canvas)
}
