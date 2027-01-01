//
//  FoodPictureSheet.swift
//  Compound
//

import SwiftUI

/// Which of the app's drawings a food or a recipe is shown with.
struct FoodPictureSheet: View {
    var detail = String(localized: "Shown wherever you see this food.")
    /// The drawing it has now, picked or by its name.
    let chosen: FoodPicture?
    /// Whether a drawing was picked, and can be taken off again.
    let canClear: Bool
    let onChoose: (FoodPicture) -> Void
    let onClear: () -> Void

    @State private var search = ""

    var body: some View {
        let found = isSearching ? FoodPicture.matching(search) : nil
        SheetFrame(detents: [.large]) {
            SheetTitle(title: String(localized: "Picture"), detail: detail)
            if let found { results(found) } else { everything }
        }
        // Each new list starts at its top.
        .id(found)
        .scrollDismissesKeyboard(.interactively)
        .footCard { LibrarySearchField(prompt: "Search pictures", text: $search) }
    }

    private var isSearching: Bool { search.contains { !$0.isWhitespace } }

    @ViewBuilder
    private var everything: some View {
        if canClear, let chosen { picked(chosen) }
        ForEach(FoodPictureGroup.allCases, id: \.self) { group in
            Text(verbatim: group.title).plateFont(.plateTitle).padding(.top, Spacing.s).accessibilityAddTraits(.isHeader)
            PlateGrid(columns: 4) {
                ForEach(group.pictures, id: \.self) { drawing($0) }
            }
        }
    }

    @ViewBuilder
    private func results(_ found: [FoodPicture]) -> some View {
        if found.isEmpty {
            Text("Nothing called “\(search)”").plateFont(.body).foregroundStyle(.inkSecondary)
        } else {
            PlateGrid(columns: 4) {
                ForEach(found, id: \.self) { drawing($0) }
            }
        }
    }

    /// Its ring can be a long way down, so it is named at the top, with the way back.
    private func picked(_ picture: FoodPicture) -> some View {
        HStack(spacing: Spacing.m) {
            FoodArt(name: "", picked: picture)
            Text(verbatim: picture.title).plateFont(.plateTitle)
            Spacer(minLength: Spacing.s)
            Button("Clear", action: onClear).buttonStyle(.plateQuiet)
        }
        .padding(PlateMetrics.padding)
        .plateSurface()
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
