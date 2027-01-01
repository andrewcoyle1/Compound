import SwiftUI

/// Which machine is it? Picked by its picture, or named by hand.
struct RackMachinesView: View {

    @State var presenter: RackMachinesPresenter

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        PlanPage(title: String(localized: "A Machine"), subtitle: String(localized: "find the closest")) {
            Text("Which looks like it?").plateFont(.title).accessibilityAddTraits(.isHeader)
            ChoiceRow(
                title: String(localized: "None of These"),
                detail: String(localized: "name it, and say what it works like"),
                symbol: Symbol.edit,
                isPicked: false,
                action: presenter.onNonePressed
            )
            LazyVGrid(columns: ExerciseTile.columns(dynamicTypeSize), spacing: PlateMetrics.gap) {
                ForEach(presenter.choices) { choice in
                    ExerciseTile(
                        name: choice.name,
                        imageName: choice.imageName,
                        figure: choice.isHere ? String(localized: "here") : nil,
                        isPicked: choice.id == presenter.pickedId
                    ) { presenter.onPressed(choice) }
                }
            }
        }
        .footCard(phase: presenter.pickedId, foldsBesideTab: true, staysWhole: presenter.picked != nil) { foot }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    @ViewBuilder
    private var foot: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            if let picked = presenter.picked {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(verbatim: picked.name).plateFont(.plateTitle)
                    let exercises = presenter.pickedExercises
                    if !exercises.isEmpty {
                        Text(verbatim: exercises.prefix(4).formatted(.list(type: .and)))
                            .plateFont(.detail)
                            .foregroundStyle(.inkSecondary)
                            .lineLimit(3)
                    }
                }
                Button(action: presenter.onAddPressed) {
                    Text(verbatim: picked.isHere ? String(localized: "Add Another") : String(localized: "It’s Like This One"))
                }
                .buttonStyle(.platePrimaryWide)
            }
            SearchFoot(prompt: String(localized: "Name or muscle"), text: $presenter.searchText)
        }
    }
}

extension CoreBuilder {

    func rackMachinesView(router: AnyRouter, delegate: RackMachinesDelegate) -> some View {
        RackMachinesView(
            presenter: RackMachinesPresenter(interactor: interactor, router: CoreRouter(router: router, builder: self), delegate: delegate)
        )
    }
}

extension CoreRouter {

    /// What was added is handed over once the page has closed, so that its own page opens from the one
    /// under it.
    func showRackMachinesView(delegate: RackMachinesDelegate) {
        var added: (kind: EquipmentKind, id: String)?
        router.showScreen(
            .push,
            onDidDismiss: {
                if let added { delegate.onAdded(added.kind, added.id) }
            },
            destination: { router in
                builder.rackMachinesView(router: router, delegate: RackMachinesDelegate(host: delegate.host) { added = ($0, $1) })
            }
        )
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    return RouterView { router in
        let host = GymProfilePresenter(interactor: interactor, router: CoreRouter(router: router, builder: builder), gymProfile: .mock)
        return builder.rackMachinesView(router: router, delegate: RackMachinesDelegate(host: host) { _, _ in })
    }
}
