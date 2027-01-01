import SwiftUI

/// A machine that takes plates: what it weighs with nothing on it, and where the plates go.
struct EditPlateLoadedMachineView: View {

    @State var presenter: EditPlateLoadedMachinePresenter

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private static let art: CGFloat = 150

    var body: some View {
        PlanPage(title: presenter.plateLoadedMachine.name, subtitle: String(localized: "with nothing on it")) {
            if presenter.isCustom {
                TextField("Name", text: $presenter.plateLoadedMachine.name)
                    .plateFont(.title)
                    .submitLabel(.done)
                    .padding(PlateMetrics.padding)
                    .plateSurface()
            }
            if presenter.typing == nil, presenter.imageName != nil {
                ExerciseArt(imageName: presenter.imageName).frame(maxWidth: .infinity).frame(height: Self.art)
            }
            weight
            SegmentPills(options: ExerciseWeightUnit.allCases, selection: $presenter.plateLoadedMachine.unit, title: { $0.abbreviation })
            Text("Plates go on").plateFont(.plateTitle).accessibilityAddTraits(.isHeader)
            // One side: a T-bar row or belt squat takes its plates on a single post, so the smallest
            // change is one plate rather than a pair.
            SegmentPills(
                options: [1, 2],
                selection: $presenter.plateLoadedMachine.sleeves,
                title: { $0 == 1 ? String(localized: "One Side") : String(localized: "Two Sides") }
            )
            Toggle(isOn: $presenter.plateLoadedMachine.excludesBaseFromLoad) {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text("Enter plates only").plateFont(.plateTitle)
                    Text("Sets are entered and shown as the plates loaded. The machine's weight is still added to what is recorded.")
                        .plateFont(.detail)
                        .foregroundStyle(.inkSecondary)
                }
            }
            .padding(Spacing.l)
            .plateSurface()
            ProgressNote(
                symbol: Symbol.info,
                title: String(localized: "Not on the machine?"),
                detail: String(localized: "Leave it at 0. Then we count only the plates.")
            )
        }
        .footActions(foldsBesideTab: true, staysWhole: presenter.typing != nil) {
            if let typing = presenter.typing {
                Keypad(entry: Binding(get: { presenter.typing ?? typing }, set: { presenter.onTyped($0) }))
            }
            Button("That’s It", systemImage: Symbol.selected, action: presenter.onDismissPressed).buttonStyle(.platePrimaryWide)
        }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    @ViewBuilder
    private var weight: some View {
        let unit = presenter.plateLoadedMachine.unit
        Button(action: presenter.onFigurePressed) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
                Text(verbatim: presenter.typing?.display() ?? WeightStepper.format(presenter.plateLoadedMachine.baseWeight))
                    .plateFont(.hero)
                    .contentTransition(.numericText())
                Text("\(unit.abbreviation), empty").plateFont(.title)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .contentShape(.rect)
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the keypad")
        .accessibilityAddTraits(.isButton)
        if presenter.typing == nil, !dynamicTypeSize.isAccessibilitySize {
            Ruler(
                String(localized: "Weight"),
                value: $presenter.plateLoadedMachine.baseWeight,
                scale: presenter.scale,
                spoken: { GymEquipmentFormat.weight($0, unit) }
            )
            .id(unit)
            .reachesEdges()
        }
    }
}

extension CoreBuilder {
    
    func editPlateLoadedMachineView(router: AnyRouter, plateLoadedMachine: Binding<PlateLoadedMachine>) -> some View {
        EditPlateLoadedMachineView(
            presenter: EditPlateLoadedMachinePresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                plateLoadedMachineBinding: plateLoadedMachine
            )
        )
    }
}

extension CoreRouter {
    
    func showEditPlateLoadedMachineView(plateLoadedMachine: Binding<PlateLoadedMachine>) {
        router.showScreen(.push) { router in
            builder.editPlateLoadedMachineView(router: router, plateLoadedMachine: plateLoadedMachine)
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    let plateLoadedMachine = PlateLoadedMachine.mock
    return RouterView { router in
        builder.editPlateLoadedMachineView(router: router, plateLoadedMachine: Binding.constant(plateLoadedMachine))
    }
    
}
