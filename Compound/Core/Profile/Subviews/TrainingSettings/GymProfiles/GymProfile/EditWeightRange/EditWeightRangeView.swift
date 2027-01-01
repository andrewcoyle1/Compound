import SwiftUI

struct EditWeightRangeDelegate {
    var equipmentName: String
    var range: Binding<WeightStack>
    /// The machine it is on, for its picture.
    var machine: EquipmentRef?
    /// Opens the page for a machine with levels in place of weights, once this one has closed.
    var onOnlyNumbers: (() -> Void)?
}

/// A weight stack as it looks on the machine: its plates down the left, and what they go up by. Tap a
/// plate where the steps change.
struct EditWeightRangeView: View {

    @State var presenter: EditWeightRangePresenter

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private static let slab: CGFloat = 32
    private static let art: CGFloat = 96

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                ScrollView {
                    VStack(spacing: Spacing.s) {
                        controls
                        slabs
                    }
                    .padding(.horizontal, Spacing.l)
                }
            } else {
                // Each scrolls alone, so the buttons stay beside a long stack.
                HStack(alignment: .top, spacing: Spacing.s) {
                    ScrollView { slabs }
                    ScrollView { controls }
                }
                .padding(.horizontal, Spacing.l)
            }
        }
        .scrollIndicators(.hidden)
        .foregroundStyle(.inkPrimary)
        .background(Color.canvas)
        .navigationTitle(Text(verbatim: presenter.equipmentName))
        .navigationSubtitle("read it off the stack")
        .navigationBarTitleDisplayMode(.inline)
        .footActions(foldsBesideTab: true, staysWhole: presenter.typing != nil) {
            if let typing = presenter.typing {
                Keypad(entry: Binding(get: { presenter.typing?.entry ?? typing.entry }, set: { presenter.onTyped($0) }))
            }
            Button("That’s the Stack", systemImage: Symbol.selected, action: presenter.onDismissPressed).buttonStyle(.platePrimaryWide)
        }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    private var unit: ExerciseWeightUnit { presenter.stack.unit }

    // MARK: - The plates

    private var slabs: some View {
        VStack(spacing: Spacing.xxs) {
            ForEach(Array(presenter.slabs.enumerated()), id: \.offset) { index, weight in
                let isPicked = presenter.pickedSlab == index
                Button { presenter.onSlabPressed(index) } label: {
                    HStack {
                        Text(verbatim: WeightStepper.format(weight)).plateFont(.figureMini)
                        if presenter.isUneven, index > 0, let step = presenter.stack.step(at: index) {
                            Spacer(minLength: 0)
                            Text(verbatim: "+\(WeightStepper.format(step))").plateFont(.note).opacity(0.75)
                        }
                    }
                    .padding(.horizontal, Spacing.m)
                    .frame(maxWidth: .infinity, minHeight: Self.slab)
                    .plateSurface(isPicked ? .picked : .surface, radius: Radius.s)
                }
                .buttonStyle(.platePress)
                .accessibilityLabel(Text(verbatim: GymEquipmentFormat.weight(weight, unit)))
                .accessibilityHint("Changes the steps from here down")
                .accessibilityAddTraits(isPicked ? .isSelected : [])
            }
        }
        .padding(.vertical, Spacing.s)
        .reducedMotionAnimation(.plate, value: presenter.slabs)
    }

    // MARK: - The steps

    private var controls: some View {
        VStack(spacing: Spacing.s) {
            if presenter.typing == nil, presenter.imageName != nil {
                ExerciseArt(imageName: presenter.imageName)
                    .frame(maxWidth: .infinity)
                    .frame(height: Self.art)
                    .padding(PlateMetrics.padding)
                    .plateSurface()
            }
            if let index = presenter.pickedSlab, presenter.stack.step(at: index) != nil {
                stepper(
                    index == 0 ? String(localized: "Top plate") : String(localized: "From here, steps of"),
                    weight: .slab(index),
                    onStep: presenter.onSlabStepped
                )
                note(String(localized: "Those under it follow."))
            } else {
                stepper(String(localized: "Top plate"), weight: .topPlate, onStep: presenter.onTopPlateStepped)
                if !presenter.isUneven {
                    stepper(String(localized: "Then steps of"), weight: .step, onStep: presenter.onStepStepped)
                }
                stepper(String(localized: "Plates"), figure: presenter.slabs.count.formatted(), onStep: presenter.onCountStepped)
                note(String(localized: "Tap a weight to type it exactly."))
                note(String(localized: "Do the steps change? Tap the first plate that’s different."))
            }
            if presenter.isUneven {
                Button("One Step All the Way", action: presenter.onEvenPressed).buttonStyle(PlateCanvasStyle())
            }
            addOns
            if presenter.canBeOnlyNumbers {
                Button("Only Numbers on It", action: presenter.onOnlyNumbersPressed).buttonStyle(PlateCanvasStyle())
            }
        }
        .padding(.vertical, Spacing.s)
    }

    private func note(_ text: String) -> some View {
        Text(verbatim: text)
            .plateFont(.note)
            .foregroundStyle(.inkSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Spacing.xs)
    }

    /// A weight: minus and plus go through the usual ones, and a tap on the number types any other.
    private func stepper(
        _ title: String, weight: EditWeightRangePresenter.TypedWeight, onStep: @escaping (_ isUp: Bool) -> Void
    ) -> some View {
        stepper(
            title,
            figure: presenter.figure(of: weight),
            unit: unit.abbreviation,
            isTyping: presenter.typing?.weight == weight,
            onType: { presenter.onFigurePressed(weight) },
            onStep: onStep
        )
        .accessibilityHint("Opens the keypad")
        .accessibilityAction { presenter.onFigurePressed(weight) }
    }

    private func stepper(
        _ title: String,
        figure: String,
        unit: String? = nil,
        isTyping: Bool = false,
        onType: (() -> Void)? = nil,
        onStep: @escaping (_ isUp: Bool) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(verbatim: title).plateFont(.noteStrong).foregroundStyle(.inkSecondary)
            HStack(spacing: 0) {
                Button("Less", systemImage: Symbol.decrease) { onStep(false) }
                if let onType {
                    Button(action: onType) {
                        // The unit goes under the number where there is no room beside it.
                        ViewThatFits(in: .horizontal) {
                            Figure(figure, unit: unit, font: .figureSmall)
                            VStack(spacing: 0) {
                                Figure(figure, font: .figureSmall)
                                if let unit {
                                    Text(verbatim: unit).plateFont(PlateFont.figureSmall.unit).foregroundStyle(.inkSecondary)
                                }
                            }
                        }
                        .padding(.horizontal, Spacing.xs)
                        .frame(maxWidth: .infinity, minHeight: PlateMetrics.target)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.platePress)
                    // Held, it would open and close the keypad over and over.
                    .buttonRepeatBehavior(.disabled)
                } else {
                    Figure(figure, unit: unit, font: .figureSmall).frame(maxWidth: .infinity)
                }
                Button("More", systemImage: Symbol.add) { onStep(true) }
            }
            .buttonStyle(PlateRoundStyle(size: PlateMetrics.target))
            .buttonRepeatBehavior(.enabled)
        }
        .padding(Spacing.m)
        .plateSurface(isRinged: isTyping)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityValue(Text(verbatim: [figure, unit].compactMap { $0 }.joined(separator: " ")))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onStep(true)
            case .decrement: onStep(false)
            @unknown default: break
            }
        }
    }

    // MARK: - Add-ons

    private var addOns: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text("Small weights on top").plateFont(.noteStrong)
            ForEach(Array(presenter.stack.addOns.enumerated()), id: \.offset) { index, addOn in
                HStack {
                    Text(verbatim: "+" + GymEquipmentFormat.weight(addOn, unit)).plateFont(.figureMini)
                    Spacer(minLength: 0)
                    Button("Remove", systemImage: Symbol.close) { presenter.onDeleteAddOns(at: IndexSet(integer: index)) }
                        .labelStyle(.iconOnly)
                        .foregroundStyle(.inkSecondary)
                        .frame(minWidth: PlateMetrics.target, minHeight: PlateMetrics.target)
                }
                .buttonStyle(.platePress)
            }
            HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                AutoSelectNumberField(prompt: String(localized: "Weight"), value: $presenter.newAddOn, alignment: .leading)
                    .textFieldStyle(.plain)
                    .plateFont(.figureSmall)
                    .accessibilityLabel("Add-on weight")
                Text(verbatim: unit.abbreviation).plateFont(.detailStrong).foregroundStyle(.inkSecondary)
            }
            .frame(minHeight: PlateMetrics.target)
            Button("Add", action: presenter.onAddAddOnPressed)
                .buttonStyle(PlateQuietStyle(isWide: true))
                .disabled(!presenter.canAddAddOn)
            if let message = presenter.addOnMessage {
                InlineMessage(.info, message)
            }
            Text("Like a 2 kg toggle beside the pin.").plateFont(.note).foregroundStyle(.inkSecondary)
        }
        .padding(Spacing.m)
        .plateSurface()
    }
}

extension CoreBuilder {

    func editWeightRangeView(router: AnyRouter, delegate: EditWeightRangeDelegate) -> some View {
        EditWeightRangeView(
            presenter: EditWeightRangePresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                delegate: delegate
            )
        )
    }
}

extension CoreRouter {

    func showEditWeightRangeView(delegate: EditWeightRangeDelegate) {
        var isOnlyNumbers = false
        router.showScreen(
            .push,
            onDidDismiss: {
                if isOnlyNumbers { delegate.onOnlyNumbers?() }
            },
            destination: { router in
                var inner = delegate
                if delegate.onOnlyNumbers != nil { inner.onOnlyNumbers = { isOnlyNumbers = true } }
                return builder.editWeightRangeView(router: router, delegate: inner)
            }
        )
    }
}

#Preview {
    @Previewable @State var stack = WeightStack(
        id: UUID().uuidString, name: "Preview Range", minWeight: 7, maxWeight: 98, increment: 7, unit: .kilograms, isActive: true, addOns: [2, 2]
    )
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    let delegate = EditWeightRangeDelegate(equipmentName: "Cable Lat Pulldown Machine", range: $stack)

    RouterView { router in
        builder.editWeightRangeView(router: router, delegate: delegate)
    }
}
