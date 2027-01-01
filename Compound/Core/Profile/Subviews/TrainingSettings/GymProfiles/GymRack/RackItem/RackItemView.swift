import SwiftUI

/// One thing on a gym's rack: how many there are, or that it's gone.
struct RackItemView: View {

    @State var presenter: RackItemPresenter

    var body: some View {
        let item = presenter.item
        PlanPage(title: presenter.title, subtitle: String(localized: "at \(presenter.gymName)")) {
            RackDrawing(
                kind: item.kind,
                kilograms: item.kilograms,
                heaviest: presenter.heaviest,
                colour: RackColour.ofItem(item.colour, kind: item.kind, weight: item.weight, unit: item.unit),
                height: 120
            )
            .frame(maxWidth: .infinity, minHeight: 130)
            .accessibilityHidden(true)
            HeadlineFigure(value: WeightStepper.format(item.weight), unit: item.unit.abbreviation)
            if item.kind == .plate { count(item) }
            if presenter.isChoice {
                ChoiceRow(
                    title: presenter.isLoaded ? String(localized: "This is the one you load") : String(localized: "Load This One"),
                    detail: String(localized: "Workouts count this bar’s weight."),
                    symbol: presenter.isLoaded ? Symbol.selected : Symbol.notDone,
                    isPicked: presenter.isLoaded,
                    action: presenter.onLoadPressed
                )
            }
            ProgressNote(
                symbol: Symbol.history,
                title: String(localized: "Your sets stay"),
                detail: String(localized: "Taking it off changes what we suggest here, never what you did. Add it again and it’s back.")
            )
        }
        .footActions(foldsBesideTab: true) {
            Button("Take It Off", role: .destructive, action: presenter.onTakeOffPressed)
                .buttonStyle(PlateCanvasStyle())
        }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    @ViewBuilder
    private func count(_ item: RackItem) -> some View {
        Text("How many are there?").plateFont(.plateTitle).accessibilityAddTraits(.isHeader)
        SegmentPills(
            options: [false, true],
            selection: Binding(get: { presenter.hasLimit }, set: { presenter.onLimitPicked($0) }),
            title: { $0 ? String(localized: "I Run Out") : String(localized: "No Limit") }
        )
        if let count = item.count {
            HStack(spacing: Spacing.m) {
                Figure(count.formatted(), unit: String(localized: "of them"), font: .figureLarge)
                Spacer(minLength: 0)
                Button("One Fewer", systemImage: Symbol.decrease) { presenter.onCountStepped(by: -1) }
                Button("One More", systemImage: Symbol.add) { presenter.onCountStepped(by: 1) }
            }
            .buttonStyle(.plateRound)
            .padding(Spacing.l)
            .plateSurface()
        }
        ProgressNote(
            symbol: Symbol.selected,
            title: String(localized: "It keeps your weights real"),
            detail: String(localized: "Set it only if you run out. Then we never suggest a weight you can’t load.")
        )
    }
}

extension CoreBuilder {

    func rackItemView(router: AnyRouter, delegate: RackItemDelegate) -> some View {
        RackItemView(presenter: RackItemPresenter(interactor: interactor, router: CoreRouter(router: router, builder: self), delegate: delegate))
    }
}

extension CoreRouter {

    func showRackItemView(delegate: RackItemDelegate) {
        router.showScreen(.push) { router in
            builder.rackItemView(router: router, delegate: delegate)
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    return RouterView { router in
        let host = GymProfilePresenter(interactor: interactor, router: CoreRouter(router: router, builder: builder), gymProfile: .mock)
        let item = GymProfileModel.mock.rack(.plate, unit: .kilograms).first
        return item.map { builder.rackItemView(router: router, delegate: RackItemDelegate(host: host, item: $0)) }
    }
}
