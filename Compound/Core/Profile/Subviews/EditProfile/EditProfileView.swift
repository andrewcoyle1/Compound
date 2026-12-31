import SwiftUI
import PhotosUI

struct EditProfileDelegate {
    var eventParameters: [String: Any]? {
        nil
    }
}

struct EditProfileView: View {
    
    @State var presenter: EditProfilePresenter
    let delegate: EditProfileDelegate
    
    var body: some View {
        PlanPage(title: String(localized: "Edit Profile"), subtitle: "") {
            photo
            names
            about
            activity
            SwitchPlate(
                title: String(localized: "Private profile"),
                detail: String(localized: "People must ask to follow a private profile. Until you accept, they see only your name and counts. Private profiles are left out of suggestions."),
                isOn: $presenter.isPrivate
            )
        }
        .photosPicker(isPresented: $presenter.isImagePickerPresented, selection: $presenter.selectedPhotoItem, matching: .images)
        .onAppear(perform: presenter.prefillFromCurrentUser)
        .onChange(of: presenter.selectedPhotoItem) {
            guard let newItem = presenter.selectedPhotoItem else { return }

            Task {
                do {
                    if let data = try await newItem.loadTransferable(type: Data.self) {
                        await MainActor.run {
                            presenter.selectedImageData = data
                            presenter.trackPhotoSelected()
                        }
                    }
                } catch {
                    await MainActor.run {
                        presenter.trackPhotoLoadFailed(error: error)
                    }
                }
            }
        }
        .toolbar {
            toolbarContent
        }
        .onAppear {
            presenter.onViewAppear(delegate: delegate)
        }
        .onDisappear {
            presenter.onViewDisappear(delegate: delegate)
        }
    }

    private var photo: some View {
        HStack {
            Spacer(minLength: 0)
            Group {
                if let data = presenter.selectedImageData {
#if canImport(UIKit)
                    if let uiImage = UIImage(data: data) {
                        Image(uiImage: uiImage)
                            .resizable()
                            .scaledToFill()
                            .accessibilityLabel(Text("Profile photo"))
                    }
#elseif canImport(AppKit)
                    if let nsImage = NSImage(data: data) {
                        Image(nsImage: nsImage)
                            .resizable()
                            .scaledToFill()
                    }
#endif
                } else if let profileImageUrl = presenter.currentUser?.submittedProfileImage {
                    // Use cached image
                    ImageLoaderView(urlString: profileImageUrl, imageDescription: String(localized: "Profile photo"))
                } else {
                    ImageLoaderView()
                }
            }
            .frame(width: ChartHeight.compact, height: ChartHeight.compact)
            .clipShape(.circle)
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder private var names: some View {
        ChoiceRow(
            title: String(localized: "Username"),
            detail: presenter.currentUser?.username.map { "@\($0)" } ?? String(localized: "Not set"),
            symbol: Symbol.profile, isPicked: false
        ) {
            presenter.onUsernamePressed()
        }
        VStack(alignment: .leading, spacing: Spacing.m) {
            TextField("First name", text: $presenter.firstName).textContentType(.givenName)
            Divider()
            TextField("Last name", text: $presenter.lastName).textContentType(.familyName)
        }
        .plateFont(.plateTitle)
        .padding(PlateMetrics.padding)
        .plateSurface()
    }

    private var about: some View {
        SettingSection(title: "About You") {
            VStack(spacing: Spacing.m) {
                DatePicker("Date of birth", selection: $presenter.dateOfBirth, in: ...Date(), displayedComponents: .date)
                Divider()
                // Typed in the Units screen's length unit; the presenter converts to centimetres on save.
                LabeledContent("Height") {
                    HStack(spacing: Spacing.s) {
                        TextField("Height", text: $presenter.heightText, prompt: Text("0"))
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                        Text(presenter.heightUnit.measurementAbbreviation).foregroundStyle(.inkSecondary)
                    }
                }
            }
            .plateFont(.plateTitle)
            .padding(PlateMetrics.padding)
            .plateSurface()
            // Sex, as first run asks it: only the calorie estimate uses it.
            picks(String(localized: "Sex"), Gender.allCases, $presenter.selectedGender) { $0.description }
        }
    }

    private var activity: some View {
        SettingSection(title: "How You Move") {
            picks(String(localized: "Exercise Frequency"), ExerciseFrequency.allCases, $presenter.selectedExerciseFrequency) { $0.description }
            picks(String(localized: "Daily Activity"), ActivityLevel.allCases, $presenter.selectedActivityLevel) { $0.description }
            picks(String(localized: "Cardio Experience"), CardioFitnessLevel.allCases, $presenter.selectedCardioFitnessLevel) { $0.description }
        }
    }

    private func picks<Option: Hashable>(
        _ title: String, _ options: [Option], _ selection: Binding<Option?>, name: @escaping (Option) -> String
    ) -> some View {
        SettingPicks(title: title, options: [nil] + options.map(Optional.some), selection: selection) { option in
            option.map(name) ?? String(localized: "Not specified")
        }
    }

    // A "Data Management" section sat here with two rows. Data Export was an empty closure and stays
    // unbuilt: it needs an export format and a Cloud Function, and `functions/` has no export
    // callable. Data Visibility routed to a screen that is still a template stub, and wants a privacy
    // model plus matching Firestore rules — a visibility toggle that does not restrict reads is worse
    // than no toggle. Both are recorded in the plan's deferred table.

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button(role: .close) {
                presenter.onCancelPressed()
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                presenter.presentImagePicker()
            } label: {
                Image(systemName: presenter.currentUser?.submittedProfileImage == nil ? "photo.badge.plus" : "photo.badge.checkmark")
            }
            .accessibilityLabel(presenter.currentUser?.submittedProfileImage == nil ? String(localized: "Add profile photo") : String(localized: "Change profile photo"))
        }
        // The fields above are editors, and without this nothing on the screen could be saved.
        ToolbarItem(placement: .confirmationAction) {
            if presenter.isSaving {
                ProgressView()
            } else {
                Button(role: .confirm) {
                    Task { await presenter.saveProfile() }
                }
                .disabled(!presenter.canSave)
            }
        }
    }

}

#Preview {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    let delegate = EditProfileDelegate()
    
    return RouterView { router in
        builder.editProfileView(router: router, delegate: delegate)
    }
}

extension CoreBuilder {
    
    func editProfileView(router: AnyRouter, delegate: EditProfileDelegate) -> some View {
        EditProfileView(
            presenter: EditProfilePresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            delegate: delegate
        )
    }
    
}

extension CoreRouter {
    
    func showEditProfileView(delegate: EditProfileDelegate) {
        router.showScreen(.sheet) { router in
            builder.editProfileView(router: router, delegate: delegate)
        }
    }
    
}
