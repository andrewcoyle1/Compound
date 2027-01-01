import SwiftUI

/// Something new for a gym: what it is, then the number on it.
struct RackAddView: View {

    @State var presenter: RackAddPresenter

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        PlanPage(title: String(localized: "Add to \(presenter.gymName)"), subtitle: String(localized: "what does it say on it?")) {
            PickRow(
                options: RackKind.allCases,
                selection: Binding(get: { presenter.kind }, set: { presenter.onKindPicked($0) }),
                title: \.oneTitle
            )
            if presenter.kind == .dumbbell {
                SegmentPills(
                    options: [false, true],
                    selection: Binding(get: { presenter.picked != nil }, set: { presenter.onManyPicked($0) }),
                    title: { $0 ? String(localized: "A Whole Rack") : String(localized: "One") }
                )
            }
            if let picked = presenter.picked { many(picked) } else { one }
            SegmentPills(
                options: ExerciseWeightUnit.allCases,
                selection: Binding(get: { presenter.unit }, set: { presenter.onUnitPicked($0) }),
                title: { $0.abbreviation }
            )
            notes
            if presenter.kind == .bar {
                ChoiceRow(
                    title: String(localized: "There's No Number on It"),
                    detail: presenter.isUnweighed ? String(localized: "only its plates are logged") : String(localized: "weigh it yourself"),
                    symbol: Symbol.scaleWeight,
                    isPicked: presenter.isUnweighed,
                    action: presenter.onNoNumberPressed
                )
            }
            if !presenter.otherGyms.isEmpty { whereItIs }
            ChoiceRow(
                title: String(localized: "It’s a Machine"),
                detail: String(localized: "find it by its picture"),
                symbol: Symbol.workout,
                isPicked: false,
                action: presenter.onMachinePressed
            )
        }
        .footActions(foldsBesideTab: true, staysWhole: presenter.typing != nil) { foot }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    /// Small plates travel.
    private var whereItIs: some View {
        PlateGrid {
            ChoicePlate(title: String(localized: "Only at \(presenter.gymName)"), symbol: Symbol.gym, isPicked: !presenter.isInBag) {
                presenter.isInBag = false
            }
            ChoicePlate(
                title: String(localized: "In my bag"), detail: String(localized: "on the rack of each of your gyms"),
                symbol: "backpack", isPicked: presenter.isInBag
            ) { presenter.isInBag = true }
        }
    }

    // MARK: - One

    @ViewBuilder
    private var one: some View {
        RackDrawing(
            kind: presenter.kind,
            kilograms: presenter.kilograms,
            heaviest: presenter.heaviest,
            colour: colour,
            height: 96
        )
        .frame(maxWidth: .infinity, minHeight: 104)
        .reducedMotionAnimation(.plate, value: presenter.weight)
        .accessibilityHidden(true)
        if presenter.kind == .band { colours }
        if presenter.kind == .bar {
            PickRow(
                options: presenter.barTypes,
                selection: Binding(get: { presenter.barTypeId }, set: { presenter.onBarPicked($0) }),
                title: { presenter.barName($0) }
            )
        }
        figure
        if presenter.typing == nil, !dynamicTypeSize.isAccessibilitySize {
            Ruler(
                String(localized: "Weight"),
                value: Binding(get: { presenter.weight }, set: { presenter.onWeightChanged($0) }),
                scale: presenter.scale,
                gap: 22,
                spoken: { GymEquipmentFormat.weight($0, presenter.unit) }
            )
            // Another thing or unit is another ruler.
            .id("\(presenter.kind)-\(presenter.unit)")
            .reachesEdges()
        }
    }

    private var colour: Color {
        presenter.kind == .band ? presenter.colour : RackColour.ofPlate(presenter.weight, unit: presenter.unit)
    }

    private var figure: some View {
        Button(action: presenter.onFigurePressed) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
                Text(verbatim: presenter.typing?.display() ?? WeightStepper.format(presenter.weight))
                    .plateFont(.hero)
                    .contentTransition(.numericText())
                Text(verbatim: unitText).plateFont(.title)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .contentShape(.rect)
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the keypad")
        .accessibilityAddTraits(.isButton)
    }

    private var unitText: String {
        let unit = presenter.unit.abbreviation
        return switch presenter.kind {
        case .plate, .dumbbell: String(localized: "\(unit), each one")
        case .bar: String(localized: "\(unit), empty")
        case .band: String(localized: "\(unit) at most")
        }
    }

    private var colours: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.s), count: 4), spacing: Spacing.s) {
            ForEach(RackColour.band, id: \.self) { colour in
                Button { presenter.onColourPicked(colour) } label: {
                    RoundedRectangle(cornerRadius: PlateMetrics.keyRadius, style: .continuous)
                        .fill(colour)
                        .overlay {
                            RoundedRectangle(cornerRadius: PlateMetrics.keyRadius, style: .continuous)
                                .strokeBorder(Color.inkPrimary.opacity(0.18), lineWidth: 1)
                        }
                        .frame(height: PlateMetrics.target)
                        .overlay {
                            if colour == presenter.colour {
                                Image(systemName: Symbol.selected)
                                    .plateFont(.noteStrong)
                                    .foregroundStyle(.onAccent)
                                    .frame(width: PlateMetrics.check, height: PlateMetrics.check)
                                    .background(.tint, in: .circle)
                            }
                        }
                }
                .buttonStyle(.platePress)
                .accessibilityLabel(Text(verbatim: RackColour.name(of: colour)))
                .accessibilityAddTraits(colour == presenter.colour ? .isSelected : [])
            }
        }
    }

    // MARK: - Many

    @ViewBuilder
    private func many(_ picked: Set<Double>) -> some View {
        HeadlineFigure(value: picked.count.formatted(), unit: String(localized: "to add"))
        DumbbellRackGrid(
            weights: presenter.rackWeights,
            unit: presenter.unit,
            picked: picked,
            isOnRack: presenter.isOnRack,
            onPress: presenter.onRackWeightPressed,
            onTouch: presenter.onRackWeightTouched
        )
        ProgressNote(
            symbol: Symbol.swap,
            title: String(localized: "One slide picks a row"),
            detail: String(localized: "Tap one to leave it out. Those with a check are on your rack already.")
        )
    }

    // MARK: - Notes

    @ViewBuilder
    private var notes: some View {
        if presenter.picked == nil {
            if let slip = presenter.slip {
                ProgressNote(
                    symbol: Symbol.warning,
                    title: String(localized: "\(GymEquipmentFormat.weight(presenter.weight, presenter.unit)), really?"),
                    detail: String(localized: "It looks like a zero too many. Nothing is saved yet."),
                    isWarning: true
                )
                Button(String(localized: "Make It \(GymEquipmentFormat.weight(slip, presenter.unit))"), action: presenter.onSlipPressed)
                    .buttonStyle(PlateCanvasStyle())
            } else if presenter.isRepeat {
                ProgressNote(
                    symbol: Symbol.selected,
                    title: String(localized: "You have this one"),
                    detail: String(localized: "It’s on the rack already, so there is nothing to add.")
                )
            } else if let steps = presenter.steps {
                ProgressNote(
                    symbol: Symbol.weight,
                    title: String(localized: "Steps of \(GymEquipmentFormat.weight(steps.now, presenter.unit)) on a bar"),
                    detail: String(localized: "It was \(GymEquipmentFormat.weight(steps.before, presenter.unit)), with the plates you have.")
                )
            }
            if presenter.kind == .band {
                ProgressNote(
                    symbol: Symbol.info,
                    title: String(localized: "Makers differ"),
                    detail: String(localized: "Green isn’t the same strength everywhere, so we use yours: what’s printed on it, or your best guess.")
                )
            }
        }
        if presenter.isOtherUnit {
            ProgressNote(
                symbol: Symbol.info,
                title: String(localized: "It stays in \(presenter.unit.abbreviation)"),
                detail: String(localized: "You’ll be offered it for exercises you log in \(presenter.unit.abbreviation).")
            )
        }
    }

    // MARK: - Foot

    @ViewBuilder
    private var foot: some View {
        if let typing = presenter.typing {
            Keypad(entry: Binding(get: { presenter.typing ?? typing }, set: { presenter.onTyped($0) }))
        }
        Button(action: presenter.onAddPressed) {
            HStack(spacing: Spacing.s) {
                Image(systemName: Symbol.add)
                Text(verbatim: addTitle)
            }
        }
        .buttonStyle(.platePrimaryWide)
        .disabled(!presenter.canAdd)
    }

    private var addTitle: String {
        if let picked = presenter.picked {
            return picked.isEmpty ? String(localized: "Pick Some") : String(localized: "Add \(picked.count) Pairs")
        }
        return switch presenter.kind {
        case .plate: String(localized: "Add This Plate")
        case .bar: String(localized: "Add This Bar")
        case .dumbbell: String(localized: "Add This Dumbbell")
        case .band: String(localized: "Add This Band")
        }
    }
}

/// A rack of dumbbells to pick from, by tapping or by sliding over them.
private struct DumbbellRackGrid: View {
    let weights: [Double]
    let unit: ExerciseWeightUnit
    let picked: Set<Double>
    let isOnRack: (Double) -> Bool
    let onPress: (Double) -> Void
    let onTouch: (Double) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var frames: [Double: CGRect] = [:]

    nonisolated private static let space = "dumbbells"

    var body: some View {
        let columns = dynamicTypeSize.isAccessibilitySize ? 2 : 4
        Grid(horizontalSpacing: Spacing.s, verticalSpacing: Spacing.s) {
            ForEach(Array(stride(from: 0, to: weights.count, by: columns)), id: \.self) { start in
                GridRow {
                    ForEach(weights[start..<min(start + columns, weights.count)], id: \.self) { cell($0) }
                }
            }
        }
        .coordinateSpace(.named(Self.space))
        // Sideways only, so that the page still scrolls from here.
        .simultaneousGesture(
            DragGesture(minimumDistance: Spacing.m, coordinateSpace: .named(Self.space)).onChanged { drag in
                guard abs(drag.translation.width) > abs(drag.translation.height) else { return }
                for point in [drag.startLocation, drag.location] {
                    if let weight = frames.first(where: { $0.value.contains(point) })?.key { onTouch(weight) }
                }
            }
        )
    }

    private func cell(_ weight: Double) -> some View {
        let isHere = isOnRack(weight)
        let isPicked = picked.contains(weight)
        return Button { onPress(weight) } label: {
            HStack(spacing: Spacing.xxs) {
                if isHere { Image(systemName: Symbol.selected).plateFont(.noteStrong) }
                Text(verbatim: WeightStepper.format(weight)).plateFont(.figureMini)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, minHeight: PlateMetrics.key)
            .plateSurface(isPicked ? .picked : isHere ? .done : .surface, radius: PlateMetrics.keyRadius)
        }
        .buttonStyle(.platePress)
        .disabled(isHere)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.space)) } action: { frames[weight] = $0 }
        .accessibilityLabel(Text(verbatim: GymEquipmentFormat.weight(weight, unit)))
        .accessibilityValue(isHere ? Text("On the rack") : Text(verbatim: ""))
        .accessibilityAddTraits(isPicked ? .isSelected : [])
    }
}

extension CoreBuilder {

    func rackAddView(router: AnyRouter, delegate: RackAddDelegate) -> some View {
        RackAddView(presenter: RackAddPresenter(interactor: interactor, router: CoreRouter(router: router, builder: self), delegate: delegate))
    }
}

extension CoreRouter {

    func showRackAddView(delegate: RackAddDelegate) {
        router.showScreen(.push) { router in
            builder.rackAddView(router: router, delegate: delegate)
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    return RouterView { router in
        let host = GymProfilePresenter(interactor: interactor, router: CoreRouter(router: router, builder: builder), gymProfile: .mock)
        return builder.rackAddView(router: router, delegate: RackAddDelegate(host: host, kind: .plate))
    }
}
