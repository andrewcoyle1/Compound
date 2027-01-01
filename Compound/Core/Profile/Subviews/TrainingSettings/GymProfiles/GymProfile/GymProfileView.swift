import SwiftUI
import PhotosUI

struct GymProfileDelegate {
    let onCompleted: (() -> Void)?
    let gymProfile: GymProfileModel
    /// Only these items, under `title`: one exercise variation's equipment, edited from inside a
    /// workout. `nil` is the whole gym.
    var equipment: Set<EquipmentRef>?
    var title: String?
    /// After each save, with the gym as saved.
    var onSaved: (@MainActor (GymProfileModel) -> Void)?
    /// After each edit, before it is saved: the rack under the list, which shows the same gym.
    var onEdited: (@MainActor (GymProfileModel) -> Void)?

    init(
        onCompleted: (() -> Void)? = nil,
        gymProfile: GymProfileModel,
        equipment: Set<EquipmentRef>? = nil,
        title: String? = nil,
        onSaved: (@MainActor (GymProfileModel) -> Void)? = nil,
        onEdited: (@MainActor (GymProfileModel) -> Void)? = nil
    ) {
        self.onCompleted = onCompleted
        self.gymProfile = gymProfile
        self.equipment = equipment
        self.title = title
        self.onSaved = onSaved
        self.onEdited = onEdited
    }

    var isScoped: Bool { equipment != nil }
    /// The whole gym, opened on its own: its rack. Onboarding and a workout's one exercise keep the list.
    var opensRack: Bool { !isScoped && onCompleted == nil }
}

struct GymProfileView: View {

    @Environment(\.scenePhase) private var scenePhase
    @State var presenter: GymProfilePresenter
    let delegate: GymProfileDelegate

    var body: some View {
        PlanPage(title: delegate.title ?? String(localized: "Equipment"), subtitle: String(localized: "what's here")) {
            if !delegate.isScoped {
                if let photo = presenter.gymProfile.imageUrl { header(photo) }
                TextPlate(title: "Name", text: $presenter.gymProfile.name, prompt: "Untitled Gym Profile")
            }
            SegmentPills(options: ListFilter.allCases, selection: $presenter.filter) { $0.description }
            weightSections
            otherSections
            GymProfileMachineSections(presenter: presenter)
            if presenter.hasNoMatchingEquipment {
                EmptyPlate(
                    title: String(localized: "Nothing Found"),
                    detail: String(localized: "No equipment has “\(presenter.searchQuery)” in its name.")
                )
            }
        }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { presenter.onAppInactive() }
        }
        .scrollDismissesKeyboard(.interactively)
        .toolbar { toolbarContent }
        .photosPicker(isPresented: $presenter.isImagePickerPresented, selection: $presenter.selectedPhotoItem, matching: .images)
        .onChange(of: presenter.selectedPhotoItem) {
            guard let newItem = presenter.selectedPhotoItem else { return }
            Task { await presenter.onImageSelectorChanged(newItem) }
        }
        .footCard(foldsBesideTab: true, staysWhole: delegate.onCompleted != nil) {
            VStack(spacing: Spacing.m) {
                SearchFoot(prompt: String(localized: "Filter equipment by name"), text: $presenter.searchQuery)
                if delegate.onCompleted != nil {
                    Button("Continue") { presenter.onContinuePressed(delegate: delegate) }
                        .buttonStyle(.platePrimaryWide)
                }
            }
        }
    }

    private func header(_ photo: String) -> some View {
        ImageLoaderView(
            urlString: photo,
            resizingMode: .fill,
            clipShape: AnyShape(.rect(cornerRadius: Radius.xl, style: .continuous)),
            imageDescription: String(localized: "Gym photo")
        )
        .frame(height: ChartHeight.regular)
    }

    // MARK: - The kit

    /// What has a list of weights.
    @ViewBuilder
    private var weightSections: some View {
        KitSection(title: "Free Weights", items: presenter.filteredFreeWeights) { $item in
            GymKitTile(
                name: item.name, imageName: item.imageName,
                detail: KitWeights.list(item.range.filter(\.isActive).map { ($0.availableWeights, $0.unit) }),
                editTitle: "Weights", isHere: $item.isActive
            ) { presenter.onEditFreeWeightPressed(freeWeight: $item) }
        }
        KitSection(title: "Loadable Bars", items: presenter.filteredLoadableBars) { $item in
            GymKitTile(
                name: item.name, imageName: item.imageName,
                detail: KitWeights.list(item.baseWeights.filter(\.isActive).map { ($0.baseWeight, $0.unit) }),
                editTitle: "Weights", isHere: $item.isActive
            ) { presenter.onEditLoadableBarPressed(loadableBar: $item) }
        }
        KitSection(title: "Fixed Weight Bars", items: presenter.filteredFixedWeightBars) { $item in
            GymKitTile(
                name: item.name, imageName: item.imageName,
                detail: KitWeights.list(item.baseWeights.filter(\.isActive).map { ($0.baseWeight, $0.unit) }),
                editTitle: "Weights", isHere: $item.isActive
            ) { presenter.onEditFixedWeightBarPressed(fixedWeightBar: $item) }
        }
        KitSection(title: "Bands", items: presenter.filteredBands) { $item in
            GymKitTile(
                name: item.name, imageName: item.imageName,
                detail: KitWeights.list(item.range.filter(\.isActive).map { ($0.availableResistance, $0.unit) }),
                editTitle: "Bands", isHere: $item.isActive
            ) { presenter.onEditBandPressed(band: $item) }
        }
        KitSection(title: "Body Weights", items: presenter.filteredBodyWeights) { $item in
            GymKitTile(
                name: item.name, imageName: item.imageName,
                detail: KitWeights.list(item.range.filter(\.isActive).map { ($0.availableWeights, $0.unit) }),
                editTitle: "Weights", isHere: $item.isActive
            ) { presenter.onEditBodyWeightPressed(bodyWeight: $item) }
        }
    }

    @ViewBuilder
    private var otherSections: some View {
        KitSection(title: "Benches & Racks", items: presenter.filteredSupportEquipment) { $item in
            GymKitTile(name: item.name, imageName: item.imageName, isHere: $item.isActive)
        }
        KitSection(title: "Accessories", items: presenter.filteredAccessoryEquipment) { $item in
            GymKitTile(name: item.name, imageName: item.imageName, isHere: $item.isActive)
        }
        KitSection(title: "Loadable Accessories", items: presenter.filteredLoadableAccessoryEquipment) { $item in
            GymKitTile(
                name: item.name, imageName: item.imageName,
                detail: GymEquipmentFormat.weight(item.baseWeight, item.unit),
                editTitle: "Weight", isHere: $item.isActive
            ) { presenter.onEditLoadableAccessoryEquipmentPressed(loadableAccessoryEquipment: $item) }
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        if !delegate.isScoped {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button("Add Machine", systemImage: Symbol.add) { presenter.onAddMachinePressed() }
                Button { presenter.onAddImagePressed() } label: {
                    Image(systemName: presenter.gymProfile.imageUrl == nil ? "photo.badge.plus" : "photo.badge.checkmark")
                }
                .accessibilityLabel(presenter.gymProfile.imageUrl == nil ? String(localized: "Add gym photo") : String(localized: "Change gym photo"))
            }
        }
    }
}

// MARK: - Machines

private struct GymProfileMachineSections: View {
    let presenter: GymProfilePresenter

    var body: some View {
        KitSection(title: "Cable Machines", items: presenter.filteredCableMachines) { $item in
            GymKitTile(
                name: item.name, imageName: item.imageName, detail: stackText(item),
                editTitle: "Edit Machine", isHere: $item.isActive,
                onEdit: { presenter.onEditStackMachinePressed(machine: $item) },
                onDuplicate: { presenter.onDuplicateMachinePressed(in: \.cableMachines, id: item.id) },
                onDelete: item.isCustom ? { presenter.onDeleteMachinePressed(machine: item) } : nil
            )
        }
        KitSection(title: "Plate Loaded Machines", items: presenter.filteredPlateLoadedMachines) { $item in
            GymKitTile(
                name: item.name, imageName: item.imageName, detail: baseText(item),
                editTitle: "Edit Machine", isHere: $item.isActive,
                onEdit: { presenter.onEditPlateLoadedMachinePressed(plateLoadedMachine: $item) },
                onDuplicate: { presenter.onDuplicateMachinePressed(in: \.plateLoadedMachines, id: item.id) },
                onDelete: item.isCustom ? { presenter.onDeleteMachinePressed(machine: item) } : nil
            )
        }
        KitSection(title: "Pin Loaded Machines", items: presenter.filteredPinLoadedMachines) { $item in
            GymKitTile(
                name: item.name, imageName: item.imageName, detail: stackText(item),
                editTitle: "Edit Machine", isHere: $item.isActive,
                onEdit: { presenter.onEditStackMachinePressed(machine: $item) },
                onDuplicate: { presenter.onDuplicateMachinePressed(in: \.pinLoadedMachines, id: item.id) },
                onDelete: item.isCustom ? { presenter.onDeleteMachinePressed(machine: item) } : nil
            )
        }
    }

    private func stackText<Machine: StackMachine>(_ machine: Machine) -> String {
        MachineLevels.text(machine.levels)
            ?? machine.ranges.filter(\.isActive).map { GymEquipmentFormat.stack($0) }.joined(separator: "\n")
    }

    private func baseText(_ machine: PlateLoadedMachine) -> String {
        let base = GymEquipmentFormat.weight(machine.baseWeight, machine.unit)
        return machine.sleeves == 1 ? String(localized: "Base \(base) · one side") : base
    }
}

// MARK: - Pieces

private enum KitWeights {
    /// The weights that are here, lightest first: "5 kg, 10 kg, 45 lb".
    static func list(_ weights: [(value: Double, unit: ExerciseWeightUnit)]) -> String {
        weights
            .sorted { UnitConversion.convertWeightToKg($0.value, from: $0.unit) < UnitConversion.convertWeightToKg($1.value, from: $1.unit) }
            .map { GymEquipmentFormat.weight($0.value, $0.unit) }
            .joined(separator: ", ")
    }
}

/// One kind of kit, with nothing drawn when the gym's list has none of it.
private struct KitSection<Item: Identifiable, Tile: View>: View {
    let title: LocalizedStringKey
    let items: [Binding<Item>]
    @ViewBuilder let tile: (Binding<Item>) -> Tile

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: PlateMetrics.gap, alignment: .top), count: dynamicTypeSize.isAccessibilitySize ? 1 : 2)
    }

    var body: some View {
        if !items.isEmpty {
            Text(title).plateFont(.title).padding(.top, Spacing.s).accessibilityAddTraits(.isHeader)
            // Lazy, because a gym's whole list is long and each has its picture.
            LazyVGrid(columns: columns, spacing: PlateMetrics.gap) {
                ForEach(items) { tile($0) }
            }
        }
    }
}

/// One thing in the catalogue: here or not, with the way to its weights.
private struct GymKitTile: View {
    let name: String
    let imageName: String?
    var detail: String?
    var editTitle: LocalizedStringKey?
    @Binding var isHere: Bool
    var onEdit: (() -> Void)?
    var onDuplicate: (() -> Void)?
    /// Only for the user's own machines: a catalogue one would come back on the next load.
    var onDelete: (() -> Void)?

    var body: some View {
        KitTile(title: name, detail: detail, imageName: imageName, hasArt: true, isHere: $isHere) {
            Spacer(minLength: 0)
            if let editTitle, let onEdit {
                HStack(spacing: Spacing.xs) {
                    Button(editTitle, action: onEdit)
                        .buttonStyle(PickStyle(isPicked: false, isWide: true, isOnCanvas: false))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .accessibilityHint(Text(verbatim: name))
                    if let onDuplicate { more(onDuplicate) }
                }
            }
        }
    }

    private func more(_ onDuplicate: @escaping () -> Void) -> some View {
        Menu {
            Button("Duplicate", systemImage: Symbol.duplicate, action: onDuplicate)
            if let onDelete { Button("Delete", systemImage: Symbol.delete, role: .destructive, action: onDelete) }
        } label: {
            Image(systemName: Symbol.more)
                .plateFont(.detailStrong)
                .foregroundStyle(.inkPrimary)
                .frame(width: PlateMetrics.target, height: PlateMetrics.target)
                .contentShape(.rect)
        }
        .accessibilityLabel(Text("More for \(name)"))
    }
}

extension CoreBuilder {

    func gymProfileView(router: AnyRouter, delegate: GymProfileDelegate) -> some View {
        GymProfileView(
            presenter: GymProfilePresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                gymProfile: delegate.gymProfile,
                scope: delegate.equipment,
                onSaved: delegate.onSaved,
                onEdited: delegate.onEdited
            ),
            delegate: delegate
        )
    }

}

extension CoreRouter {

    func showGymProfileView(delegate: GymProfileDelegate) {
        guard !delegate.opensRack else { return showGymRackView(delegate: delegate) }
        showGymEquipmentListView(delegate: delegate)
    }

    /// Every item the catalogue has, with its switch.
    func showGymEquipmentListView(delegate: GymProfileDelegate) {
        router.showScreen(.push) { router in
            builder.gymProfileView(router: router, delegate: delegate)
        }
    }

}

#Preview {
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    let delegate = GymProfileDelegate(gymProfile: GymProfileModel.mock)
    return RouterView { router in
        builder.gymProfileView(router: router, delegate: delegate)
    }

}
