import SwiftUI

struct EquipmentPickerDelegate {
    let items: [AnyEquipment]
    let headerTitle: String
    var chosenItem: Binding<[EquipmentRef]>

    init(
        items: [AnyEquipment],
        headerTitle: String = String(localized: "Equipment"),
        chosenItem: Binding<[EquipmentRef]>
    ) {
        self.items = items
        self.headerTitle = headerTitle
        self.chosenItem = chosenItem
    }
}

struct EquipmentPickerView: View {

    @State var presenter: EquipmentPickerPresenter
    let delegate: EquipmentPickerDelegate
    @Binding private var chosenItems: [EquipmentRef]
    @State private var searchQuery: String = ""
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    init(presenter: EquipmentPickerPresenter, delegate: EquipmentPickerDelegate) {
        self.presenter = presenter
        self.delegate = delegate
        self._chosenItems = delegate.chosenItem
    }

    var body: some View {
        PlanPage(title: delegate.headerTitle, subtitle: String(localized: "\(chosenItems.count) picked")) {
            let sections = sectionedEquipment
            if sections.isEmpty, !searchQuery.isEmpty {
                Text("No results for “\(searchQuery)”").plateFont(.body).foregroundStyle(.inkSecondary)
            }
            ForEach(sections) { section in
                Text(section.kind.sectionTitle).plateFont(.title).accessibilityAddTraits(.isHeader).padding(.top, Spacing.s)
                // Lazy, because the catalogue is long and each has its picture: decoding them all at once froze the app.
                LazyVGrid(columns: columns, spacing: PlateMetrics.gap) {
                    ForEach(section.items, id: \.self) { plate($0) }
                }
            }
        }
        .footCard {
            SearchFoot(prompt: String(localized: "Filter equipment by name"), text: $searchQuery)
        }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close) { presenter.onDismissPressed() }
            }
        }
    }

    private var columns: [GridItem] {
        let across = dynamicTypeSize.isAccessibilitySize ? 1 : horizontalSizeClass == .regular ? 3 : 2
        return Array(repeating: GridItem(.flexible(), spacing: PlateMetrics.gap, alignment: .top), count: across)
    }

    private func plate(_ item: AnyEquipment) -> some View {
        let isPicked = chosenItems.contains(item.ref)
        return Button { presenter.onSelect(item: item, binding: $chosenItems) } label: {
            ArtPlate(title: item.name, imageName: item.picture, surface: isPicked ? .picked : .surface)
        }
        .buttonStyle(.platePress)
        .accessibilityAddTraits(isPicked ? .isSelected : [])
    }
}

private extension EquipmentPickerView {
    struct EquipmentSection: Identifiable {
        let kind: EquipmentKind
        let items: [AnyEquipment]

        var id: EquipmentKind { kind }
    }

    var filteredItems: [AnyEquipment] {
        FuzzySearch.narrow(delegate.items, to: searchQuery, order: .asListed) { [[$0.name]] }
    }

    var sectionedEquipment: [EquipmentSection] {
        let groupedItems = Dictionary(grouping: filteredItems, by: { $0.ref.kind })
        let sections = groupedItems.map { kind, items in
            EquipmentSection(
                kind: kind,
                items: items.sorted { lhs, rhs in
                    let comparison = lhs.name.localizedCaseInsensitiveCompare(rhs.name)
                    if comparison == .orderedSame {
                        return lhs.ref.id < rhs.ref.id
                    }
                    return comparison == .orderedAscending
                }
            )
        }
        return sections.sorted { lhs, rhs in
            let comparison = lhs.kind.sectionTitle.localizedCaseInsensitiveCompare(rhs.kind.sectionTitle)
            if comparison == .orderedSame {
                return lhs.kind.rawValue < rhs.kind.rawValue
            }
            return comparison == .orderedAscending
        }
    }
}

extension CoreBuilder {

    func equipmentPickerView(router: AnyRouter, delegate: EquipmentPickerDelegate) -> some View {
        EquipmentPickerView(
            presenter: EquipmentPickerPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            delegate: delegate
        )
    }

}

extension CoreRouter {

    func showEquipmentPickerView(delegate: EquipmentPickerDelegate) {
        router.showScreen(.sheet) { router in
            builder.equipmentPickerView(router: router, delegate: delegate)
        }
    }

}

#Preview {
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    let delegate = EquipmentPickerDelegate(
        items: GymProfileModel.mock.freeWeights.map(AnyEquipment.init),
        headerTitle: "Free Weights",
        chosenItem: .constant([FreeWeights.mock.equipmentRef])
    )

    return RouterView { router in
        builder.equipmentPickerView(router: router, delegate: delegate)
    }

}
