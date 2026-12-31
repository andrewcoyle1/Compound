//
//  AddMealSheets.swift
//  Compound
//

import PhotosUI
import SwiftUI

/// What the meal logger opens over itself. Native sheets, because each edits the presenter's meal.
struct AddMealSheets: ViewModifier {
    @Bindable var presenter: AddMealPresenter
    @Binding var pickedPhoto: PhotosPickerItem?

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $presenter.isEditingMealTime) { mealTime }
            .sheet(isPresented: $presenter.isShowingNutrients) { NutrientsSheet(presenter: presenter) }
            .fullScreenCover(isPresented: $presenter.isCameraShown) {
                ProgressPhotoCameraPicker { image in
                    Task { await presenter.onPhotoPicked(image) }
                }
                .ignoresSafeArea()
            }
            .photosPicker(isPresented: $presenter.isPhotoLibraryShown, selection: $pickedPhoto, matching: .images)
            .onChange(of: pickedPhoto) { _, picked in
                guard let picked else { return }
                pickedPhoto = nil
                Task {
                    guard let data = try? await picked.loadTransferable(type: Data.self), let image = UIImage(data: data) else {
                        presenter.onPhotoUnreadable()
                        return
                    }
                    await presenter.onPhotoPicked(image)
                }
            }
    }

    private var mealTime: some View {
        WhenSheet(title: String(localized: "Meal Time"), date: presenter.mealLog.date) { presenter.updateMealTime($0) }
    }
}

/// Every nutrient of the plate, alone or with the rest of its day.
///
/// Values only, no progress bars. The diet plan sets targets for the four macros and nothing else, so a bar
/// for saturated fat or selenium would have to invent the target it fills.
private struct NutrientsSheet: View {
    @Bindable var presenter: AddMealPresenter

    var body: some View {
        SheetFrame(detents: [.large]) {
            SheetTitle(title: String(localized: "All Nutrients"))
            SegmentPills(options: NutritionScope.allCases, selection: $presenter.nutritionScope, title: \.title)
            ForEach(Macros.allCases, id: \.self) { category in
                section(for: category)
            }
        }
        .onChange(of: presenter.nutritionScope) { presenter.onNutritionScopeChanged() }
    }

    @ViewBuilder
    private func section(for category: Macros) -> some View {
        let nutrients = presenter.breakdown(for: category)
        PlateRows(title: category.name) {
            if nutrients.isEmpty {
                Text("None of the foods on this plate record \(category.name.lowercased()) data.")
                    .plateFont(.detail)
                    .foregroundStyle(.inkSecondary)
                    .padding(.vertical, Spacing.m)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ForEach(nutrients) { nutrient in
                    ValueRow(name: nutrient.name, value: presenter.formatted(nutrient))
                }
            }
        }
    }
}
