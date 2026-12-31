//
//  FoodPictureSheet.swift
//  Compound
//

import SwiftUI

/// Which of the app's drawings a food is shown with.
struct FoodPictureSheet: View {
    /// The drawing it has now, picked or by its name.
    let chosen: FoodPicture?
    /// Whether a drawing was picked, and can be taken off again.
    let canClear: Bool
    let onChoose: (FoodPicture) -> Void
    let onClear: () -> Void

    var body: some View {
        SheetFrame(detents: [.large]) {
            SheetTitle(title: String(localized: "Picture"), detail: String(localized: "Shown wherever you see this food."))
            PlateGrid(columns: 4) {
                ForEach(FoodPicture.allCases, id: \.self) { drawing($0) }
            }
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
    FoodPictureSheet(chosen: .bread, canClear: false, onChoose: { _ in }, onClear: { })
}

#Preview("Picked, dark") {
    FoodPictureSheet(chosen: .shake, canClear: true, onChoose: { _ in }, onClear: { })
        .preferredColorScheme(.dark)
}
