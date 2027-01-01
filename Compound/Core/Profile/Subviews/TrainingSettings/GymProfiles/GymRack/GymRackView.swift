import SwiftUI

/// A gym, as what is on its rack: tap anything to change it.
struct GymRackView: View {

    @Environment(\.scenePhase) private var scenePhase
    @State var presenter: GymRackPresenter

    private static let height: CGFloat = 48
    private static let machine: CGFloat = 60

    var body: some View {
        @Bindable var host = presenter.host
        PlanPage(title: presenter.title, subtitle: String(localized: "tap anything to change it")) {
            TextField("Name this gym", text: $host.gymProfile.name)
                .plateFont(.title)
                .submitLabel(.done)
                .padding(PlateMetrics.padding)
                .plateSurface()
            ForEach(RackKind.allCases) { shelf($0) }
            machines
            ChoiceRow(
                title: String(localized: "Everything Else"),
                detail: String(localized: "benches, belts, fixed bars, and a photo"),
                symbol: Symbol.equipment,
                isPicked: false,
                action: presenter.onEverythingElsePressed
            )
        }
        .footAction(String(localized: "Add Something"), symbol: Symbol.add) { presenter.onAddPressed(.plate) }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { presenter.onAppInactive() }
        }
    }

    // MARK: - Shelves

    private func shelf(_ kind: RackKind) -> some View {
        let items = presenter.items(kind)
        let heaviest = items.map(\.kilograms).max() ?? 0
        // All or none: the row takes its height from its first item.
        let isCaptioned = kind != .plate || items.contains { $0.unit != presenter.unit }
        return RackShelf(title: kind.title, add: String(localized: "Add"), isEmpty: items.isEmpty) {
            presenter.onAddPressed(kind)
        } content: {
            ForEach(items) { item in
                Button { presenter.onItemPressed(item) } label: {
                    VStack(spacing: Spacing.xs) {
                        RackDrawing(
                            kind: kind,
                            kilograms: item.kilograms,
                            heaviest: heaviest,
                            colour: RackColour.ofItem(item.colour, kind: kind, weight: item.weight, unit: item.unit),
                            figure: WeightStepper.format(item.weight),
                            height: Self.height
                        )
                        .frame(minWidth: PlateMetrics.target, minHeight: Self.height)
                        if isCaptioned {
                            Text(verbatim: GymEquipmentFormat.weight(item.weight, item.unit)).plateFont(.note).foregroundStyle(.inkSecondary)
                        }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.platePress)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: spoken(item)))
                .accessibilityAddTraits(.isButton)
            }
        }
    }

    private func spoken(_ item: RackItem) -> String {
        let weight = GymEquipmentFormat.weight(item.weight, item.unit)
        return [item.name ?? item.kind.oneTitle, weight].joined(separator: ", ")
    }

    private var machines: some View {
        let machines = presenter.machines
        return RackShelf(title: String(localized: "Machines"), add: String(localized: "Add"), isEmpty: machines.isEmpty, onAdd: presenter.onAddMachinePressed) {
            ForEach(machines) { machine in
                Button { presenter.onMachinePressed(machine) } label: {
                    VStack(spacing: Spacing.xs) {
                        Group {
                            if machine.imageName == nil {
                                Image(systemName: Symbol.equipment).plateFont(.title).foregroundStyle(.inkSecondary)
                            } else {
                                ExerciseArt(imageName: machine.imageName)
                            }
                        }
                        .frame(width: Self.machine, height: Self.machine)
                        Text(verbatim: machine.name)
                            .plateFont(.note)
                            .foregroundStyle(.inkSecondary)
                            .lineLimit(2, reservesSpace: true)
                            .multilineTextAlignment(.center)
                    }
                    .frame(width: Self.machine + Spacing.xl)
                    .contentShape(.rect)
                }
                .buttonStyle(.platePress)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
                .contextMenu { menu(for: machine) }
            }
        }
    }

    @ViewBuilder
    private func menu(for machine: RackMachine) -> some View {
        if machine.hasStacks {
            Button("All Its Stacks", systemImage: Symbol.volume) { presenter.onStacksPressed(machine) }
            Button("Only Numbers on It", systemImage: Symbol.levels) { presenter.onOnlyNumbersPressed(machine) }
        }
        Button("There Are Two of These", systemImage: Symbol.duplicate) { presenter.onDuplicatePressed(machine) }
        Button(
            machine.isCustom ? String(localized: "Delete") : String(localized: "Take It Off"),
            systemImage: machine.isCustom ? Symbol.delete : Symbol.decrease,
            role: .destructive
        ) { presenter.onRemovePressed(machine) }
    }
}

/// One kind of thing, side by side, with a plus for one more.
private struct RackShelf<Content: View>: View {
    let title: String
    let add: String
    let isEmpty: Bool
    let onAdd: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(verbatim: title).plateFont(.plateTitle).accessibilityAddTraits(.isHeader)
                Spacer()
                Button(action: onAdd) {
                    Image(systemName: Symbol.add)
                        .plateFont(.plateTitle)
                        .frame(width: PlateMetrics.target, height: PlateMetrics.target)
                        .contentShape(.rect)
                }
                .buttonStyle(.platePress)
                .accessibilityLabel(Text(verbatim: "\(add), \(title)"))
            }
            if isEmpty {
                Text("None yet").plateFont(.detail).foregroundStyle(.inkSecondary)
            } else {
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .bottom, spacing: Spacing.s) { content }
                        .padding(.horizontal, PlateMetrics.padding)
                }
                .scrollIndicators(.hidden)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, -PlateMetrics.padding)
            }
        }
        .padding(.leading, PlateMetrics.padding)
        .padding(.trailing, isEmpty ? Spacing.xs : PlateMetrics.padding)
        .padding(.bottom, PlateMetrics.padding)
        .padding(.top, Spacing.xs)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface()
    }
}

extension CoreBuilder {

    func gymRackView(router: AnyRouter, delegate: GymProfileDelegate) -> some View {
        let router = CoreRouter(router: router, builder: self)
        let host = GymProfilePresenter(interactor: interactor, router: router, gymProfile: delegate.gymProfile, onSaved: delegate.onSaved)
        return GymRackView(presenter: GymRackPresenter(interactor: interactor, router: router, host: host))
    }
}

extension CoreRouter {

    func showGymRackView(delegate: GymProfileDelegate) {
        router.showScreen(.push) { router in
            builder.gymRackView(router: router, delegate: delegate)
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    return RouterView { router in
        builder.gymRackView(router: router, delegate: GymProfileDelegate(gymProfile: .mock))
    }
}
