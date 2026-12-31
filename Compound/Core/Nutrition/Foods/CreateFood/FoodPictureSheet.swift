//
//  FoodPictureSheet.swift
//  Compound
//

import SwiftUI

/// What a food is shown with: one of the app's drawings, or a photo of one's own.
struct FoodPictureSheet: View {
    /// The drawing it has now, picked or by its name.
    let chosen: FoodPicture?
    /// Whether a drawing or a photo was picked, and can be taken off again.
    let canClear: Bool
    let onChoose: (FoodPicture) -> Void
    let onPhoto: () -> Void
    let onClear: () -> Void

    var body: some View {
        SheetFrame(detents: [.large]) {
            SheetTitle(title: String(localized: "Picture"), detail: String(localized: "One of our drawings, or a photo of your own."))
            PlateGrid(columns: 4) {
                ForEach(FoodPicture.allCases, id: \.self) { drawing($0) }
            }
            Button("Choose a Photo", systemImage: Symbol.photo, action: onPhoto).buttonStyle(.plateQuietWide)
            if canClear {
                Button("Clear", action: onClear).buttonStyle(.plateQuietWide)
            }
        }
    }

    private func drawing(_ picture: FoodPicture) -> some View {
        Button { onChoose(picture) } label: {
            FoodArt(name: "", picked: picture)
                .frame(maxWidth: .infinity)
                .padding(.vertical, PlateMetrics.padding)
                .plateSurface(isRinged: picture == chosen)
        }
        .buttonStyle(.platePress)
        .accessibilityLabel(Text(verbatim: picture.title))
        .accessibilityAddTraits(picture == chosen ? .isSelected : [])
    }
}

#Preview("By its name") {
    FoodPictureSheet(chosen: .bread, canClear: false, onChoose: { _ in }, onPhoto: { }, onClear: { })
}

#Preview("Picked, dark") {
    FoodPictureSheet(chosen: .shake, canClear: true, onChoose: { _ in }, onPhoto: { }, onClear: { })
        .preferredColorScheme(.dark)
}
