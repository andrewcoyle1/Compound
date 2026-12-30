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
        NavigationStack {
            VStack {
                DatePicker(
                    "Logged at",
                    selection: Binding(
                        get: { presenter.mealLog.date },
                        set: { presenter.updateMealTime($0) }
                    ),
                    displayedComponents: [.date, .hourAndMinute]
                )
                .datePickerStyle(.graphical)
                Spacer(minLength: 0)
            }
            .padding(.horizontal)
            .navigationTitle("Meal Time")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) { presenter.onMealTimeCancelled() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm) { presenter.isEditingMealTime = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

/// Every nutrient of the plate, alone or with the rest of its day.
///
/// Values only, no progress bars. The diet plan sets targets for the four macros and nothing else, so a bar
/// for saturated fat or selenium would have to invent the target it fills.
private struct NutrientsSheet: View {
    @Bindable var presenter: AddMealPresenter

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Scope", selection: $presenter.nutritionScope) {
                        ForEach(NutritionScope.allCases) { scope in
                            Text(scope.title).tag(scope)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .removeListRowFormatting()
                }
                ForEach(Macros.allCases, id: \.self) { category in
                    section(for: category)
                }
            }
            .onChange(of: presenter.nutritionScope) { presenter.onNutritionScopeChanged() }
            .navigationTitle("All Nutrients")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { presenter.isShowingNutrients = false }
                }
            }
        }
    }

    private func section(for category: Macros) -> some View {
        Section {
            let nutrients = presenter.breakdown(for: category)
            if nutrients.isEmpty {
                Text("None of the foods on this plate record \(category.name.lowercased()) data.")
                    .font(.rowDetail)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(nutrients) { nutrient in
                    LabeledContent(nutrient.name, value: presenter.formatted(nutrient))
                }
            }
        } header: {
            Text(category.name)
        }
    }
}
